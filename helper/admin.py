#!/usr/bin/python3 -I
"""Privileged, single-request operations for a standalone Samba server."""
import datetime
import fcntl
import grp
import ipaddress
import json
import os
from pathlib import Path
import pwd
import re
import select
import socket
import subprocess
import sys
import tempfile

ROOT = Path('/etc/samba')
MARK = '# OmaSamba v1 '
BIN = Path('/usr/bin')


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def command(tool, *args, data=None, strict=True):
    result = subprocess.run([BIN / tool, *args], input=data or '', text=True,
                            capture_output=True, timeout=45, errors='replace')
    if strict and result.returncode:
        raise RuntimeError((result.stderr or result.stdout or tool + ' failed').strip()[:3000])
    return result


def account(name):
    check(re.fullmatch('[a-z_][a-z0-9_-]{0,30}', name) and name != 'root', 'Invalid account')
    if pwd.getpwnam(name).pw_uid < 1000:
        raise ValueError('System account')
    return name


def members(value):
    return list(dict.fromkeys(x.strip() for x in value.split(',') if x.strip()))


def folder(value):
    path = Path(value)
    check(path.is_absolute() and path.is_dir() and str(path.resolve()) == value
          and len(path.parts) >= 3 and path.parts[1] in ('srv','home','mnt','media','run')
          and (path.parts[1]!='run' or value.startswith('/run/media/'))
          and not any(p.startswith('.') for p in path.parts[1:])
          and re.fullmatch(r'[/\w .+-]+', value) and value == value.strip(),
          'Use a real, non-hidden subdirectory of /srv, /home, /mnt, /media or /run/media')
    return path


def private_net(net):
    return any(net.subnet_of(ipaddress.IPv4Network(prefix))
               for prefix in ('10.0.0.0/8','172.16.0.0/12','192.168.0.0/16'))


def render(model, validate=True):
    wg = model['workgroup']
    check(re.fullmatch('[A-Z0-9_-]{1,15}', wg), 'Invalid workgroup')
    host = model['host']
    check(re.fullmatch('[A-Za-z0-9-]{1,15}',host), 'Invalid host')
    lines = [MARK + json.dumps(model, ensure_ascii=True, sort_keys=True), '[global]',
             '    netbios name = '+host, '    server role = standalone server', '    workgroup = ' + wg,
             '    map to guest = Never', '    server min protocol = SMB2_02',
             '    load printers = no', '    disable spoolss = yes', '    logging = systemd']
    seen = {'homes','printers','print$','ipc$','global'}
    for share in model['shares']:
        name = share['name']
        check(re.fullmatch(r'[\w][\w .-]{0,62}', name) and name == name.strip()
              and name.casefold() not in seen, 'Invalid or duplicate share')
        seen.add(name.casefold())
        path = str(folder(share['path'])) if validate else share['path']
        readers, writers = members(share['read']), members(share['write'])
        check(readers or writers, 'At least one account or @group is required')
        for member in (readers + writers if validate else []):
            if member.startswith('@'):
                check(re.fullmatch('@[a-z_][a-z0-9_-]{0,30}',member)
                      and grp.getgrnam(member[1:]).gr_gid >= 1000, 'Invalid group')
            else:
                account(member)
        lines += ['', '['+name+']', '    path = '+path, '    guest ok = no',
                  '    read only = yes', '    valid users = '+' '.join(readers+writers),
                  '    browseable = '+('no' if share.get('hidden') else 'yes')]
        if writers:
            lines.append('    write list = '+' '.join(writers))
        if share.get('network'):
            net = ipaddress.IPv4Network(share['network'])
            check(private_net(net) and net.prefixlen >= 8, 'Private IPv4 network required')
            lines += ['    hosts allow = 127.0.0.1 '+str(net), '    hosts deny = ALL']
    return '\n'.join(lines)+'\n'


def read_model(text):
    check(text.startswith(MARK), 'External smb.conf: read-only')
    model = json.loads(text.splitlines()[0][len(MARK):])
    check(render(model, validate=False) == text, 'Manual edits detected, refusing to overwrite')
    return model


def atomic(path, text, validate=False):
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as tmp:
        temp = Path(tmp.name)
        try:
            tmp.write(text)
            tmp.flush()
            os.fsync(tmp.fileno())
            if validate:
                command('testparm','-s',str(temp))
            os.replace(temp,path)
        finally:
            temp.unlink(missing_ok=True)


def change(op, req):
    ROOT.mkdir(mode=0o755,exist_ok=True)
    cfg = ROOT/'smb.conf'
    check(not cfg.is_symlink(), 'Symbolic link')
    old = cfg.read_text() if cfg.exists() else None
    if op == 'init':
        check(old is None, 'smb.conf already exists')
        host = re.sub('[^A-Za-z0-9-]', '-', socket.gethostname().split('.')[0])[:15].strip('-') or 'OMASAMBA'
        model = {'shares':[], 'workgroup':req['workgroup'].upper(), 'host':host}
    else:
        check(old is not None, 'Missing smb.conf')
        model = read_model(old)
    backups = ROOT/'omasamba-backups'
    backups.mkdir(mode=0o700,exist_ok=True)
    if op == 'restore':
        check(re.fullmatch(r'[0-9-]+\.conf',req['backup']), 'Invalid backup')
        model = read_model((backups/req['backup']).read_text())
    elif op == 'workgroup':
        model['workgroup'] = req['workgroup'].upper()
    elif op in ('add','edit','remove'):
        shares = model['shares']
        if op != 'add':
            original = req['original']
            check(original in shares, 'Share changed, refresh first')
            shares.remove(original)
        if op != 'remove':
            shares.append({k:req[k] for k in ('name','path','read','write','hidden','network')})
    new = render(model, validate=op!='backup')
    stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f.conf')
    if old is not None:
        atomic(backups/stamp,old)
    if op == 'backup':
        return stamp
    active = command('systemctl','is-active','smb.service',strict=False)
    check(active.stdout.strip() in ('inactive','active','failed'), 'Unknown service state')
    check((cfg.read_text() if cfg.exists() else None) == old, 'Concurrent change')
    atomic(cfg,new,True)
    if active.returncode == 0:
        try:
            command('systemctl','reload','smb.service')
        except Exception:
            if old is None:
                cfg.unlink()
            else:
                atomic(cfg,old)
                command('systemctl','reload','smb.service',strict=False)
            raise
    return command('testparm','-s',str(cfg)).stdout


def info():
    cfg = ROOT/'smb.conf'
    model = {}
    if cfg.exists():
        text = cfg.read_text()
        if text.startswith(MARK):
            model = json.loads(text.splitlines()[0][len(MARK):])
    return {'model':model, 'backups':sorted((p.name for p in (ROOT/'omasamba-backups').glob('*.conf')),reverse=True),
            'report':command('testparm','-s',str(cfg)).stdout if cfg.exists() else ''}


def execute(req):
    op = req['op']
    if op in ('init','add','edit','remove','workgroup','restore','backup'):
        result = change(op,req)
        return {**info(), 'report':result}
    if op == 'inspect':
        return info()
    if op == 'sessions':
        return {'report':command('smbstatus').stdout}
    if op == 'disconnect':
        ip = ipaddress.ip_address(req['ip'])
        check(not ip.is_unspecified and not ip.is_multicast, 'Invalid IP')
        command('smbcontrol','smbd','kill-client-ip',str(ip))
        return {'report':command('smbstatus').stdout}
    if op == 'logs':
        return {'report':command('journalctl','--no-pager','-u','smb.service','-n','150','-o','short-iso').stdout}
    if op == 'diagnose':
        output = []
        for args in [('testparm','-s'),('systemctl','status','smb.service','--no-pager'),
                     ('ss','-ltn'),('ufw','status','verbose')]:
            if (BIN/args[0]).exists():
                r = command(*args,strict=False)
                output.extend(['$ '+' '.join(args),r.stdout,r.stderr])
        return {'report':'\n'.join(output)}
    if op in ('allow','revoke'):
        net = ipaddress.IPv4Network(req['network'])
        check(private_net(net) and net.prefixlen >= 16, 'Use a private IPv4 subnet /16 or narrower')
        command('ufw',*(['delete'] if op=='revoke' else []),'allow','from',str(net),'to','any','port','445','proto','tcp')
        return {'report':command('ufw','status','verbose').stdout}
    if op == 'permissions':
        p = str(folder(req['path']))
        return {'report':command('namei','-l',p).stdout+command('getfacl','-p',p).stdout}
    if op in ('create','password','enable','disable','delete','users'):
        if op!='users':
            user = account(req['user'])
            if op == 'create':
                names = command('pdbedit','-L').stdout.splitlines()
                check(not any(line.split(':')[0].casefold() == user for line in names), 'Account exists')
            if op in ('create','password'):
                secret = req.pop('password')
                check(len(secret)>=12 and not any(c in secret for c in '\n\r\0'), 'Invalid password')
                command('smbpasswd','-s',*(['-a'] if op=='create' else []),user,data=(secret+'\n')*2)
            else:
                command('smbpasswd',{'enable':'-e','disable':'-d','delete':'-x'}[op],user)
        return {'report':command('pdbedit','-L').stdout}
    if op in ('group','join','leave'):
        group = req['group']
        check(re.fullmatch('smb-[a-z][a-z0-9_-]{0,25}',group), 'Use smb-…')
        if op == 'group':
            command('groupadd',group)
        else:
            check(grp.getgrnam(group).gr_gid>=1000, 'System group')
            command('gpasswd','-a' if op=='join' else '-d',account(req['user']),group)
        return {'report':command('getent','group',group).stdout}
    raise ValueError('Unknown operation')


if __name__=='__main__':
    os.umask(0o077)
    try:
        check(os.geteuid()==0, 'Administrator rights required')
        request = json.loads(sys.stdin.buffer.readline(65537))
        check(len(sys.argv) == 2 and sys.argv[1] == request.get('op'), 'Action mismatch')
        if request.get('op') in ('watch-sessions','watch-logs'):
            # The caller closes the pipe on navigation or exit. Limit the
            # lifetime of a single authorization even if the caller stalls.
            op = request['op'].removeprefix('watch-')
            for _ in range(120):
                result = execute({'op':op})
                print(json.dumps(result), flush=True)
                if select.select([sys.stdin],[],[],5)[0]:
                    break
            sys.exit(0)
        with open('/run/omasamba.lock','a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            print(json.dumps(execute(request)))
    except Exception as exc:
        print(str(exc),file=sys.stderr)
        sys.exit(1)
