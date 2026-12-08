#!/usr/bin/env python3
"""Canonical compile inputs match the current generator, and a rebuild matches.

Source comparison always runs. Binary comparison runs when
arm-linux-gnueabihf-gcc is on PATH. This file does not edit the generator,
session90.h, or compiler flags.
"""
import hashlib
import shutil
import tempfile
import unittest
from pathlib import Path

import shipped_sources as shipped

ROOT = shipped.ROOT


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class ShippedSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._tmp = tempfile.TemporaryDirectory(prefix='utr-shipped-')
        cls.tmp = Path(cls._tmp.name)
        cls.emitted = cls.tmp / 'emitted'
        shipped.emit_sources(cls.emitted)
        cls.replayed = cls.tmp / 'replayed'
        shipped.replay_runtime(cls.replayed)

    @classmethod
    def tearDownClass(cls):
        cls._tmp.cleanup()

    def test_compile_inputs_match_generator(self):
        bad = shipped.mismatched(
            shipped.SHIPPED, self.emitted, shipped.COMPILE_INPUTS,
        )
        self.assertEqual(bad, [], 'canonical compile inputs drifted: ' + ', '.join(bad))

    def test_loop_header_is_the_tracked_header(self):
        emitted = (self.emitted / 'loop90.h').read_bytes()
        tracked = (ROOT / 'web' / 'loop90.h').read_bytes()
        self.assertEqual(emitted, tracked)

    def test_gateway_keeps_the_token_file_rewrite(self):
        # Same postcondition as web/build-host.sh. Byte equality above already
        # covers the text; this names the check a reviewer looks for.
        for path in (shipped.SHIPPED / 'gateway.c', self.emitted / 'gateway.c'):
            text = path.read_text()
            self.assertIn('auth-token', text)
            self.assertNotIn('ADMIN_AUTH', text)
            self.assertNotIn('#include "auth.h"', text)

    def test_runtime_scripts_match_replay(self):
        bad = []
        for generated, tracked in shipped.RUNTIME_FILES.items():
            expected = shipped.RUNTIME / tracked
            actual = self.replayed / generated
            if not expected.is_file() or not actual.is_file():
                bad.append(generated)
            elif expected.read_bytes() != actual.read_bytes():
                bad.append(generated)
        self.assertEqual(bad, [], 'canonical runtime drifted: ' + ', '.join(bad))

    def test_a_changed_byte_is_rejected(self):
        scratch = self.tmp / 'mutated'
        if scratch.exists():
            shutil.rmtree(scratch)
        shutil.copytree(shipped.SHIPPED, scratch)
        gateway = scratch / 'gateway.c'
        gateway.write_bytes(gateway.read_bytes() + b'\n')
        bad = shipped.mismatched(scratch, self.emitted, shipped.COMPILE_INPUTS)
        self.assertEqual(bad, ['gateway.c'])

    def test_missing_compile_section_fails_closed(self):
        with self.assertRaises(SystemExit) as raised:
            shipped.extract_compile_body('no compile section\n')
        self.assertIn('not found', str(raised.exception))

    def test_router_reach_in_compile_section_is_refused(self):
        body = (
            shipped.START
            + ''.join(shipped.NEEDLES)
            + '\n$CC -o utr-web backend.c\nssh utr uptime\n'
        )
        with self.assertRaises(SystemExit) as raised:
            shipped.extract_compile_body(body + shipped.END)
        self.assertIn('reaches the router', str(raised.exception))

    def test_binaries_match_when_compiler_present(self):
        if shutil.which('arm-linux-gnueabihf-gcc') is None:
            self.skipTest('arm-linux-gnueabihf-gcc is not installed')
        generated = self.tmp / 'bin-generated'
        canonical = self.tmp / 'bin-canonical'
        shipped.compile_generated(generated)
        shipped.compile_canonical(canonical)
        for name in shipped.BINARIES:
            self.assertTrue((generated / name).is_file(), name)
            self.assertEqual(
                digest(generated / name),
                digest(canonical / name),
                name + ' differs from the generator build',
            )
        # The tail regenerates page.h from the captured index.html.
        self.assertEqual(
            (canonical / 'page.h').read_bytes(),
            (shipped.SHIPPED / 'page.h').read_bytes(),
        )
        self.assertEqual(
            (canonical / 'loop90.h').read_bytes(),
            (ROOT / 'web' / 'loop90.h').read_bytes(),
        )


if __name__ == '__main__':
    unittest.main()
