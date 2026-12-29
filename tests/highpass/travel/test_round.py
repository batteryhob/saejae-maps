#!/usr/bin/env python3
"""Which file becomes the way back, and what a batch reports when there is none. Made-up plans and maps, no Godot."""
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import TestCase, main, mock
import io
import json
import sys
import tempfile

sys.dont_write_bytecode = True
import run
import route
import suite


def phase(field, entry, *steps, **more):
    return dict(start='map', map=field, entry=entry, steps=list(steps), **more)


def way(field, said, **more):
    """A way back that is told from the others by its sample."""
    return phase(field, 'JK' if field == 'j' else 'KL', dict(op='hold', ticks=1, sample=said), **more)


class RoundTest(TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix='saejae-round-')
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / 'project/maps').mkdir(parents=True)
        (self.root / 'project/project.godot').touch()
        for field in 'jkl':
            for suffix in ('.tscn', '_data.gd'):
                (self.root / 'project/maps' / (field + suffix)).touch()
        self.write('j/main', phase('j', 'start', dict(op='use', id='j_story')))
        self.write('k/main', phase('k', 'JK', dict(op='hold', ticks=1)))
        self.write('l/main', phase('l', 'KL', dict(op='use', id='l_help'), dict(op='gate', expect='shut')))
        self.write('j/reverse', way('j', 'j/reverse'))
        self.write('j/back', way('j', 'j/back'))
        self.write('l/reverse', way('l', 'l/reverse'))

    def write(self, name, *runs):
        path = self.root / 'plans' / (name + '.json')
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(dict(runs=runs)), encoding='utf-8')

    def down(self, back=None):
        """The three ways back in the joined round trip, last map first."""
        joined, = route.round_trip(4, back=back, root=self.root / 'plans')['runs']
        return [s['sample'] for s in joined['steps'] if 'sample' in s][:3]

    def batch(self, *options):
        """The whole batch with a player that passes everything it is given."""
        played = []

        def play_one(args, batch, group, path):
            played.append(f'{group}-{path.stem}')
            return dict(plan=played[-1], project_sha256='same', engine='same')

        out = Path(tempfile.mkdtemp(dir=self.root))
        argv = ['run.py', '--stage', '4', '--source', str(self.root / 'project'), '--plans', str(self.root / 'plans'),
                '--out', str(out), *options]
        said = io.StringIO()
        engine = mock.patch.object(suite.subprocess, 'run', side_effect=AssertionError('The real player was called.'))
        with engine, mock.patch.object(run, 'play_one', play_one), mock.patch.object(sys, 'argv', argv), \
                redirect_stdout(said), redirect_stderr(said):
            try:
                code = run.main()
            except SystemExit as stop:
                code = stop.code
        reports = [json.loads(p.read_text(encoding='utf-8')) for p in out.glob('*/summary.json')]
        return code, played, said.getvalue(), reports[0] if reports else None

    def test_order(self):
        """--back, then reverse.json, then the run return in k.json, then back.json."""
        self.write('k/back', way('k', 'k/back'))
        self.assertEqual(self.down(), ['l/reverse', 'k/back', 'j/reverse'])
        self.write('k', way('k', 'another run', name='k_w1'))
        self.assertEqual(self.down()[1], 'k/back')
        self.write('k', way('k', 'another run', name='k_w1'), way('k', 'k#return', name='return'))
        self.assertEqual(self.down()[1], 'k#return')
        self.write('k/reverse', way('k', 'k/reverse'))
        self.assertEqual(self.down()[1], 'k/reverse')
        self.write('k/other', way('k', 'k/other'))
        self.assertEqual(self.down({'k': 'other.json'})[1], 'k/other')

    def test_no_way_back(self):
        code, played, said, summary = self.batch()
        self.assertTrue(code)
        self.assertFalse(summary['complete'])
        self.assertEqual([row['plan'] for row in summary['failed']], ['cross-round'])
        self.assertIn('NOT COVERED: no way back for k ', summary['failed'][0]['error'])
        self.assertIn('NOT COVERED cross-round: no way back for k ', said)
        self.assertEqual(played, ['j-back', 'j-main', 'j-reverse', 'k-main', 'l-main', 'l-reverse',
                                  'cross-forward', 'cross-without-j_story', 'cross-without-l_help'])
        self.assertEqual(summary['expected'], len(played) + 1)
        code, _, said, summary = self.batch('--check')
        self.assertIn('NOT COVERED', code)
        self.assertIsNone(summary)
        self.assertNotIn('cross-round', said.splitlines()[-1])  # the list of valid plans

    def test_back_json_completes_the_round(self):
        self.write('k/back', way('k', 'k/back'))
        code, played, said, summary = self.batch()
        self.assertFalse(code)
        self.assertTrue(summary['complete'])
        self.assertEqual(played[-1], 'cross-round')
        self.assertIn('no reverse plan for k, using back.json', said)
        self.assertNotIn('NOT COVERED', said)
        self.assertFalse(self.batch('--check')[0])

    def test_only_forward_was_asked_for(self):
        code, played, _, summary = self.batch('--group', 'cross', '--only', 'forward')
        self.assertFalse(code)
        self.assertEqual((played, summary['complete']), (['cross-forward'], True))


if __name__ == '__main__':
    main()
