"""Edit only the selected directory's access ACL, as its owner."""
import contextlib
import fcntl
import grp
import json
import os
from pathlib import Path
import pwd
import subprocess
import sys
import tempfile


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


@contextlib.contextmanager
def directory(name):
    path = Path(name)
    require(path.is_absolute() and name == str(path) and '..' not in path.parts
            and len(path.parts) >= 3, 'Invalid directory')
    flags = os.O_DIRECTORY | os.O_NOFOLLOW | os.O_RDONLY
    fd = os.open('/', flags)
    try:
        for part in path.parts[1:]:
            child = os.open(part, flags, dir_fd=fd)
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def tool(fd, *args, data=''):
    result = subprocess.run(['/usr/bin/'+args[0], *args[1:], '/proc/self/fd/'+str(fd)],
                            input=data, text=True, capture_output=True, pass_fds=(fd,), timeout=10)
    require(result.returncode == 0, result.stderr.strip() or args[0])
    return result.stdout.strip()


def access(fd):
    return tool(fd, 'getfacl', '-acEnp')


def bits(value):
    return set(value.replace('-', ''))


def new_acl(before, key, mode):
    require(mode in ('r-x', 'rwx', 'remove'), 'Invalid access')
    entries = dict(line.rsplit(':', 1) for line in before.splitlines() if line)
    if mode == 'remove':
        require(key in entries, 'No named ACL entry')
        del entries[key]
    else:
        mask = bits(entries.get('mask:', entries['group:']))
        extra = bits(mode) - mask
        # Widening the mask must never unlock dormant permissions on another entry.
        for name, value in entries.items():
            if name not in ('user:', 'other:', 'mask:', key):
                require(not (extra & bits(value)), 'ACL mask conflict')
        entries[key] = mode
        entries['mask:'] = ''.join(c if c in mask | bits(mode) else '-' for c in 'rwx')
    return ''.join(k+':'+v+'\n' for k,v in entries.items())


def store(path, value):
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as f:
        try:
            json.dump(value, f)
            f.flush()
            os.fsync(f.fileno())
            os.replace(f.name, path)
        finally:
            Path(f.name).unlink(missing_ok=True)


def execute(req, state):
    with directory(req['path']) as fd:
        st = os.fstat(fd)
        before = access(fd)
        if req['op']=='acl-show':
            return tool(fd,'getfacl','-cp')
        require(st.st_uid == os.getuid(), 'Only the directory owner can change access here')
        require(req['path'] != str(Path.home()), 'Select a shared subdirectory')
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        state.mkdir(parents=True, mode=0o700, exist_ok=True)
        saved = state / f'{st.st_dev}-{st.st_ino}.json'
        if req['op']=='acl-undo':
            require(saved.is_file(), 'No saved ACL')
            record = json.loads(saved.read_text())
            require(record['path']==req['path'] and record['after']==before and
                    record['ctime']==st.st_ctime_ns, 'Directory changed since edit')
            target = record['before']+'\n'
        else:
            require(req['op']=='acl-edit', 'Unknown operation')
            principal = req['principal'].strip()
            if principal.startswith('@'):
                gid = grp.getgrnam(principal[1:]).gr_gid
                require(gid != st.st_gid and 1000 <= gid < 65534, 'Choose another non-system group')
                key = f'group:{gid}'
            else:
                uid = pwd.getpwnam(principal).pw_uid
                require(uid != st.st_uid and 1000 <= uid < 65534, 'Choose another non-system user')
                key = f'user:{uid}'
            target = new_acl(before, key, req['mode'])
        require(access(fd)==before, 'ACL changed during edit')
        tool(fd, 'setfacl','-n','--set-file=-',data=target)
        if req['op']=='acl-undo':
            saved.unlink()
        else:
            try:
                store(saved,dict(before=before, after=access(fd), path=req['path'],
                                 ctime=os.fstat(fd).st_ctime_ns))
            except Exception:
                tool(fd,'setfacl','-n','--set-file=-',data=before+'\n')
                raise
        return tool(fd, 'getfacl','-cp')


if __name__=='__main__':
    try:
        root = Path(os.getenv('XDG_STATE_HOME') or Path.home()/'.local/state')
        print(execute(json.load(sys.stdin),root/'omasamba/acl'))
    except Exception as exc:
        print(str(exc),file=sys.stderr)
        sys.exit(1)
