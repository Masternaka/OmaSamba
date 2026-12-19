"""Opt-in login mounts and service notifications for the graphical session."""
import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit, unquote

CONFIG = Path(os.getenv('XDG_CONFIG_HOME') or Path.home()/'.config')/'omasamba/mounts.json'
MOUNTS = 'omasamba-mounts.service'
ALERTS = 'omasamba-alerts.service'


def validate(uri):
    parts = urlsplit(uri)
    if (parts.scheme != 'smb' or not parts.hostname or '@' in parts.netloc or
            parts.query or parts.fragment or '%' in parts.netloc or
            not parts.path.strip('/') or any(c in unquote(uri) for c in '\r\n\0\\') or
            any(part in ('.','..') for part in unquote(parts.path).split('/'))):
        raise ValueError('smb://server/share')
    return uri.rstrip('/')


def profiles():
    if not CONFIG.exists():
        return []
    data = json.loads(CONFIG.read_text())
    if not isinstance(data,list):
        raise ValueError('Invalid mounts.json')
    return [validate(uri) for uri in data]


def save(items):
    with tempfile.NamedTemporaryFile(dir=CONFIG.parent, mode='w', delete=False) as file:
        try:
            json.dump(items,file,indent=2)
            file.flush()
            os.fsync(file.fileno())
            os.replace(file.name,CONFIG)
        finally:
            Path(file.name).unlink(missing_ok=True)


def systemctl(*args, strict=True):
    r = subprocess.run(['/usr/bin/systemctl','--user',*args], capture_output=True,
                       text=True, timeout=25)
    if strict and r.returncode:
        raise RuntimeError(r.stderr.strip() or r.stdout.strip() or 'systemctl failed')
    return r.stdout.strip() or 'unknown'


def preferences(req):
    op = req['op']
    if op in ('login-add','login-drop'):
        uri = validate(req['uri'])
        CONFIG.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
        with open(CONFIG.with_suffix('.lock'), 'a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX)
            before = profiles()
            new = [item for item in before if item != uri]
            if op == 'login-add':
                new.append(uri)
            elif uri not in before:
                raise ValueError('Unknown share')
            systemctl('daemon-reload')
            save(new)
            try:
                systemctl('enable' if new else 'disable', MOUNTS)
            except Exception:
                save(before)
                raise
    elif op in ('alerts-on','alerts-off'):
        systemctl('daemon-reload')
        systemctl('enable' if op=='alerts-on' else 'disable','--now',ALERTS)
    elif op!='session-status':
        raise ValueError('Unknown operation')
    return dict(profiles=profiles(), enabled=systemctl('is-enabled',ALERTS,strict=False),
                alerts=systemctl('is-active',ALERTS,strict=False),
                login=systemctl('is-enabled',MOUNTS,strict=False),report='')


def message(key):
    language = Path.home()/'.config/omarchy/language'
    code = language.read_text().strip().split('-')[0] if language.is_file() else 'en'
    labels = {
        'inactive': ('SMB stopped', 'Le service SMB est arrêté', 'SMB er stoppet', 'توقفت خدمة SMB'),
        'active': ('SMB is running again', 'Le service SMB fonctionne à nouveau', 'SMB kører igen', 'عادت خدمة SMB'),
        'failed': ('SMB failed', 'Le service SMB est en échec', 'Fejl i SMB', 'فشلت خدمة SMB'),
        'removed': ('A login share disconnected', 'Un partage automatique a été déconnecté', 'En deling blev afbrudt', 'انقطع اتصال مشاركة'),
        'mount': ('Login mounts failed', 'Échecs de montage à la connexion', 'Fejl ved montering', 'فشل التركيب عند الدخول')
    }
    return labels[key][{'fr':1, 'da':2, 'ar':3}.get(code,0)]


def notify(message, urgent=False):
    subprocess.run(['/usr/bin/notify-send','-a','OmaSamba','-i','omasamba','-u',
                    'critical' if urgent else 'normal','OmaSamba',message],timeout=8,check=False)


def mount(uri):
    result = subprocess.run(['/usr/bin/gio','mount',validate(uri)],stdin=subprocess.DEVNULL,
                            capture_output=True,timeout=20,env={**os.environ,'LC_ALL':'C'})
    return result.returncode==0 or b'already mounted' in result.stderr.lower()


def login():
    # Retry once after the network has had time to come up. Never prompt on stdin.
    pending = profiles()
    for attempt in range(2):
        if attempt and pending:
            time.sleep(12)
        for uri in pending.copy():
            try:
                if mount(uri):
                    pending.remove(uri)
            except subprocess.TimeoutExpired:
                pass
    if pending:
        notify(message('mount')+' · '+str(len(pending)),True)
        return 1
    return 0


def event(previous, current):
    if previous == current:
        return None
    if current=='failed' or (current=='inactive' and previous=='active'):
        return (message(current), True)
    if current=='active' and previous in ('inactive','failed'):
        return (message('active'),False)
    return None


def monitor():
    from gi.repository import GLib, Gio
    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    dest = 'org.freedesktop.systemd1'
    path = '/org/freedesktop/systemd1'
    manager = dest+'.Manager'
    def call(obj, iface, method, args=None):
        return bus.call_sync(dest,obj,iface,method,args,None,Gio.DBusCallFlags.NONE,5000,None)
    call(path,manager,'Subscribe')
    unit = call(path,manager,'LoadUnit',GLib.Variant('(s)',('smb.service',))).unpack()[0]
    props = 'org.freedesktop.DBus.Properties'
    iface = dest+'.Unit'
    def state():
        return call(unit,props,'Get',GLib.Variant('(ss)',(iface,'ActiveState'))).unpack()[0]
    previous = state()
    if previous=='failed':
        notify(message('failed'),True)
    def changed(bus,sender,obj,interface,signal,params):
        nonlocal previous
        current = params.unpack()[1].get('ActiveState')
        if current not in ('active','failed','inactive'):
            return
        transition = event(previous,current)
        previous = current
        if transition:
            notify(*transition)
    bus.signal_subscribe(dest,props,'PropertiesChanged',unit,iface,Gio.DBusSignalFlags.NONE,changed)
    volumes = Gio.VolumeMonitor.get()
    def removed(monitor, mounted):
        uri = mounted.get_root().get_uri().rstrip('/')
        if uri.startswith('smb://') and any(item==uri or item.startswith(uri+'/') for item in profiles()):
            notify(message('removed'), True)
    volumes.connect('mount-removed',removed)
    GLib.MainLoop().run()


if __name__=='__main__':
    try:
        if sys.argv[1:]==['login']:
            sys.exit(login())
        elif sys.argv[1:]==['alerts']:
            monitor()
        else:
            print(json.dumps(preferences(json.load(sys.stdin))))
    except Exception as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
