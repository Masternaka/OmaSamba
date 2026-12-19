import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'helper'))
import access
import session


class AccessTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.path=self.root/'folder'
        self.path.mkdir(mode=0o700)
        self.state=self.root/'history'
        self.req=dict(op='acl-edit',path=str(self.path),principal='alex',mode='r-x')
        for fn,identity in [('pwd.getpwnam',SimpleNamespace(pw_uid=56431)),
                            ('grp.getgrnam',SimpleNamespace(gr_gid=56432))]:
            mock=patch(fn,return_value=identity)
            mock.start()
            self.addCleanup(mock.stop)

    def show(self):
        return subprocess.check_output(['getfacl','-cEnp',self.path],text=True)

    def apply(self,**changes):
        return access.execute(dict(self.req,**changes),self.state)

    def test_access_and_undo_preserve_defaults(self):
        child=self.path/'unchanged'
        child.touch()
        subprocess.run(['setfacl','-m','d:group:56433:r-x',self.path],check=True)
        old=self.show()
        self.apply()
        self.assertIn('user:56431:r-x',self.show())
        self.assertIn('default:group:56433:r-x',self.show())
        self.assertNotIn('56431',subprocess.check_output(['getfacl','-cEnp',child],text=True))
        self.apply(op='acl-undo')
        self.assertEqual(old,self.show())

    def test_group_and_remove(self):
        self.apply(principal='@team',mode='rwx')
        self.assertIn('group:56432:rwx',self.show())
        self.apply(principal='@team',mode='remove')
        self.assertNotIn('56432',self.show())
        self.apply(op='acl-undo')
        self.assertIn('group:56432:rwx',self.show())

    def test_reject_widening_mask(self):
        subprocess.run(['setfacl','-m','u:56430:rwx,m:r-x',self.path],check=True)
        old=self.show()
        with self.assertRaisesRegex(ValueError,'mask'):
            self.apply(mode='rwx')
        self.assertEqual(old,self.show())

    def test_undo_rejects_another_change(self):
        self.apply()
        os.chmod(self.path,0o700)
        with self.assertRaisesRegex(ValueError,'changed'):
            self.apply(op='acl-undo')

    def test_symlink_rejected(self):
        link=self.root/'link'
        link.symlink_to(self.path)
        with self.assertRaises(OSError):
            self.apply(path=str(link))

    def test_rollback_if_history_fails(self):
        old=self.show()
        with patch.object(access,'store',side_effect=OSError), self.assertRaises(OSError):
            self.apply()
        self.assertEqual(self.show(),old)


class SessionTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.uri='smb://nas.example/photos'
        self.units=patch.object(session,'systemctl',return_value='inactive')
        self.ctl=self.units.start()
        self.addCleanup(self.units.stop)
        config=patch.object(session,'CONFIG',Path(tmp.name)/'mounts.json')
        config.start()
        self.addCleanup(config.stop)

    def test_add_drop(self):
        for _ in range(2):
            session.preferences(dict(op='login-add',uri=self.uri+'/'))
        self.assertEqual(session.profiles(),[self.uri])
        self.assertEqual(0o600,session.CONFIG.stat().st_mode & 0o777)
        self.ctl.assert_any_call('enable',session.MOUNTS)
        session.preferences(dict(op='login-drop',uri=self.uri))
        self.ctl.assert_any_call('disable',session.MOUNTS)
        self.assertEqual([],session.profiles())

    def test_bad_profiles(self):
        for uri in ('file:///home','smb://user:pass@nas/share','smb://nas/',
                    'smb://nas/../foo','smb://nas/foo?password=foo','smb://nas/a%0Ab'):
            with self.assertRaises(ValueError):
                session.preferences(dict(op='login-add',uri=uri))
        self.ctl.assert_not_called()
        self.assertFalse(session.CONFIG.exists())

    def test_rollback(self):
        session.save([self.uri])
        self.ctl.side_effect=['',RuntimeError('failed')]
        with self.assertRaises(RuntimeError):
            session.preferences(dict(op='login-drop',uri=self.uri))
        self.assertEqual([self.uri],session.profiles())

    def test_retry(self):
        session.save([self.uri,'smb://nas.example/docs'])
        with patch.object(session,'mount',side_effect=[True,False,True]) as run, \
                patch.object(session.time,'sleep'), patch.object(session,'notify') as notify:
            self.assertEqual(0,session.login())
            self.assertEqual(run.call_count,3)
            notify.assert_not_called()

    def test_failure_notification(self):
        session.save([self.uri])
        with patch.object(session,'mount',return_value=False), \
                patch.object(session.time,'sleep'), patch.object(session,'notify') as notify:
            self.assertEqual(1,session.login())
            notify.assert_called_once()
            self.assertNotIn(self.uri,str(notify.call_args))

    def test_alert_toggle(self):
        session.preferences(dict(op='alerts-on'))
        self.ctl.assert_any_call('enable','--now',session.ALERTS)
        session.preferences(dict(op='alerts-off'))
        self.ctl.assert_any_call('disable','--now',session.ALERTS)

    def test_transitions(self):
        self.assertIsNone(session.event('active','active'))
        self.assertTrue(session.event('active','failed')[1])
        self.assertTrue(session.event('active','inactive')[1])
        self.assertFalse(session.event('failed','active')[1])


if __name__=='__main__':
    unittest.main()
