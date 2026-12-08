#!/usr/bin/env python3
"""The current gateway link binds libc symbols immediately and stays ET_EXEC.

Source-level only. It does not cross-compile and it does not touch a router.
PIE and stack protection stay off this line. The backend link line is unchanged.
"""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
V90 = ROOT / 'web' / 'utr-v90-install.sh'


def link_lines(text):
    gateway = backend = None
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith('$CC ') and '-o utr-gateway-lan ' in stripped:
            gateway = stripped
        elif stripped.startswith('$CC ') and stripped.endswith('-o utr-web backend.c'):
            backend = stripped
    return gateway, backend


class GatewayBindNowLink(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.gateway, cls.backend = link_lines(V90.read_text())

    def test_gateway_binds_immediately_and_is_not_pie(self):
        self.assertIsNotNone(self.gateway)
        for flag in (
            '-Wl,-z,now',
            '-fno-pie',
            '-no-pie',
            '-fno-stack-protector',
            '-nostdlib',
            '-Wl,-e,_start',
            '-Wl,--dynamic-linker=/lib/ld-musl-arm.so.1',
        ):
            self.assertIn(flag, self.gateway)
        self.assertEqual(self.gateway.count('-fstack-protector'), 0)
        self.assertEqual(self.gateway.count('-fno-stack-protector'), 1)
        self.assertEqual(self.gateway.count('-Wl,-z,now'), 1)

    def test_pie_and_stack_protector_stay_off(self):
        self.assertNotIn('-fPIE', self.gateway)
        self.assertNotIn(' -pie', self.gateway)
        self.assertNotIn('-Wl,-z,lazy', self.gateway)
        self.assertNotIn('-fstack-protector-strong', self.gateway)
        self.assertNotIn('-fstack-protector-all', self.gateway)
        self.assertNotIn('-fstack-protector ', self.gateway)

    def test_backend_and_older_installers_keep_their_lines(self):
        self.assertIsNotNone(self.backend)
        self.assertIn('-static', self.backend)
        self.assertNotIn('-fPIE', self.backend)
        self.assertNotIn('-z,now', self.backend)
        self.assertNotIn('-z,lazy', self.backend)
        older = (ROOT / 'web' / 'utr-v80-install.sh').read_text()
        self.assertIn(
            '-fno-stack-protector -fno-builtin -fno-pie -no-pie -nostdlib',
            older,
        )
        self.assertNotIn('-Wl,-z,now', older)


if __name__ == '__main__':
    unittest.main()
