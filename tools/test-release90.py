#!/usr/bin/env python3
import unittest, importlib.util
from pathlib import Path
spec=importlib.util.spec_from_file_location('stock',Path(__file__).with_name('stock-config90.py'))
m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
class Tests(unittest.TestCase):
 def test_absent(self):
  x='netconf.1.ip=192.168.29.1\nother=value\n'; y,old=m.change(x,'add'); self.assertEqual(old,'absent'); self.assertEqual(m.change(y,'remove',old)[0],x)
 def test_disabled(self):
  x='other=value\ncron.status=disabled\n'; y,old=m.change(x,'add'); self.assertEqual(m.change(y,'remove',old)[0],x)
 def test_enabled(self):
  x='other=value\ncron.status=enabled\n'; y,old=m.change(x,'add'); self.assertEqual(m.change(y,'remove',old)[0],x)
 def test_existing_job(self):
  with self.assertRaises(ValueError): m.change('cron.2.job.1.cmd=other\n','add')
 def test_duplicate(self):
  with self.assertRaises(ValueError): m.change('cron.status=enabled\ncron.status=disabled\n','add')
 def test_tamper(self):
  y,old=m.change('x=y\n','add')
  with self.assertRaises(ValueError): m.change(y.replace('job.1.cmd='+m.CMD,'job.1.cmd=/other'),'remove',old)
 def test_extra_slot(self):
  y,old=m.change('x=y\n','add')
  with self.assertRaises(ValueError): m.change(y+'cron.1.job.2.cmd=other\n','remove',old)
 def test_other_slot_preserved(self):
  y,old=m.change('x=y\n','add'); z,_=m.change(y+'cron.2.job.1.cmd=other\n','remove',old); self.assertIn('cron.2.job.1.cmd=other',z); self.assertIn('cron.status=enabled',z); self.assertNotIn(m.CMD,z)
 def test_bad_state(self):
  with self.assertRaises(ValueError): m.change('cron.status=unknown\n','add')
if __name__=='__main__': unittest.main(verbosity=2)
