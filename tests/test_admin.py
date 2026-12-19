from pathlib import Path
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'helper'))
import admin

class Config(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.cfg = self.root/'smb.conf'
        self.calls = []
        self.fail = False
        for attr,value in [('ROOT',self.root),('command',self.invoke),('folder',Path),('account',str)]:
            stub = patch.object(admin,attr,value)
            stub.start()
            self.addCleanup(stub.stop)
        self.request = dict(name='Photos',path='/srv/team photos',read='alex',write='sam',
                            network='192.168.7.0/24',hidden=True)
        admin.change('init',dict(workgroup='studio'))

    def invoke(self, tool, *args, **kwargs):
        self.calls.append((tool,args))
        if tool=='systemctl' and args[0]=='reload' and self.fail and kwargs.get('strict',True):
            raise RuntimeError('reload')
        if tool=='testparm' and os.getenv('OMASAMBA_TESTPARM'):
            options = ['--option='+key+'='+str(self.root) for key in ('state directory','cache directory','lock directory','private dir','pid directory')]
            result = subprocess.run([os.environ['OMASAMBA_TESTPARM'],*options,*args],capture_output=True,text=True)
            self.assertEqual(result.returncode,0,result.stderr)
            return result
        return subprocess.CompletedProcess(args,0,'active\n','')

    def test_lifecycle(self):
        admin.change('add',self.request)
        text=self.cfg.read_text()
        self.assertIn('valid users = alex sam',text)
        self.assertIn('write list = sam',text)
        self.assertIn('hosts deny = ALL',text)
        self.assertIn('guest ok = no',text)
        self.assertEqual(self.cfg.stat().st_mode & 0o777,0o600)
        stamp=admin.change('backup',{})
        admin.change('edit',dict(self.request,original=self.request,write=''))
        self.assertNotIn('write list',self.cfg.read_text())
        admin.change('restore',dict(backup=stamp))
        self.assertEqual(self.cfg.read_text(),text)
        admin.change('remove',dict(original=self.request))
        self.assertNotIn('[Photos]',self.cfg.read_text())

    def test_rollback(self):
        old=self.cfg.read_bytes()
        self.fail=True
        with self.assertRaises(RuntimeError):
            admin.change('add',self.request)
        self.assertEqual(self.cfg.read_bytes(),old)

    def test_external(self):
        for data in ('[global]\n', self.cfg.read_text()+'# manual edit\n'):
            self.cfg.write_text(data)
            for op in ('init','add'):
                with self.assertRaises(ValueError):
                    admin.change(op,self.request)
            self.assertEqual(self.cfg.read_text(),data)

    def test_validation(self):
        for change in [dict(name='global'),dict(name='bad\nname'),dict(read='',write=''),dict(network='0.0.0.0/0')]:
            with self.assertRaises(ValueError):
                admin.change('add',dict(self.request,**change))
        with self.assertRaises(ValueError):
            admin.change('restore',dict(backup='../test.conf'))
        admin.change('add',self.request)
        with self.assertRaises(ValueError):
            admin.change('add',dict(self.request,name='photos'))

    def test_configuration_failure_leaves_original(self):
        old=self.cfg.read_bytes()
        def failing(tool,*args,**kwargs):
            if tool=='testparm':
                raise RuntimeError('invalid')
            return self.invoke(tool,*args,**kwargs)
        with patch.object(admin,'command',failing), self.assertRaises(RuntimeError):
            admin.change('add',self.request)
        self.assertEqual(old,self.cfg.read_bytes())

    def test_firewall_limits(self):
        for network in ('0.0.0.0/0','8.8.8.0/24','10.0.0.0/8'):
            with self.assertRaises(ValueError):
                admin.execute(dict(op='allow',network=network))
        self.assertFalse(any(call[0]=='ufw' for call in self.calls))

    def test_account_creation_does_not_reset_password(self):
        with patch.object(admin,'command',return_value=subprocess.CompletedProcess([],0,'alex:1000:Alex','')) as cmd:
            with self.assertRaises(ValueError):
                admin.execute(dict(op='create',user='alex',password='example-only!'))
            cmd.assert_called_once_with('pdbedit','-L')

    def test_refuse_unknown(self):
        with self.assertRaises(ValueError):
            admin.execute(dict(op='unknown'))

    def test_password_stdin(self):
        with patch.object(admin,'command',return_value=subprocess.CompletedProcess([],0,'','')) as cmd:
            admin.execute(dict(op='password',user='alex',password='example-only!'))
            call=cmd.call_args_list[0]
            self.assertNotIn('example-only!',str(call.args))
            self.assertEqual(call.kwargs['data'],'example-only!\nexample-only!\n')

if __name__=='__main__':
    unittest.main()
