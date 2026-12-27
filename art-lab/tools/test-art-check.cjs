// 저장소 루트에서 node art-lab/tools/test-art-check.cjs
// 임시 저장소의 인덱스와 Git 객체만 쓴다. 장면 본문·실행 검수는 Godot에서 따로 한다.
const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const { mkdtempSync, rmSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

const base = 'c999ca317247564ad048f87db1ae87e5c8aed750';
const checker = join(__dirname, 'art-check.cjs');
const options = { encoding: 'utf8' };
const objects = execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-path', 'objects'], options).trim();
const env = { ...process.env };
for (const name of execFileSync('git', ['rev-parse', '--local-env-vars'], options).trim().split('\n')) {
  delete env[name];
}
env.GIT_ALTERNATE_OBJECT_DIRECTORIES = objects;
const cwd = mkdtempSync(join(tmpdir(), 'saejae-art-check-'));
const git = (args, input) => execFileSync('git', args, { ...options, cwd, env, input }).trim();
const run = (...args) => spawnSync(process.execPath, [checker, ...args], { ...options, cwd, env });

function report(...args) {
  const { status, stdout, stderr } = run(...args);
  assert.equal(status, 0, stderr);
  return JSON.parse(stdout);
}
function reject(reason, ...args) {
  const { status, stderr } = run(...args);
  assert.equal(status, 1, '거부해야 하는 후보 ' + args.join(' '));
  assert.match(stderr, reason);
}

// [경로, 파일 내용, Git 모드] 순서. null은 삭제, 160000은 서브모듈이다.
function candidate(parent, ...entries) {
  git(['read-tree', parent]);
  for (const [path, body = 'sample', mode = '100644'] of entries) {
    if (body === null) {
      git(['update-index', '--force-remove', '--', path]);
    } else {
      const object = mode === '160000' ? base : git(['hash-object', '-w', '--stdin'], body);
      git(['update-index', '--add', '--cacheinfo', mode, object, path]);
    }
  }
  return git(['commit-tree', git(['write-tree']), '-p', parent, '-m', 'fixture']);
}
const rechecks = r => r.crossings.filter(x => x.recheck).map(x => x.key);
const rebuilds = r => r.maps.filter(x => x.rebuild).map(x => x.id);

try {
  git(['init', '-q', '--object-format=sha1']);
  git(['config', 'user.name', 'Fixture']);
  git(['config', 'user.email', 'fixture@example.invalid']);
  git(['config', 'diff.ignoreSubmodules', 'all']);

  const initial = report(base);
  assert.deepEqual(initial.maps.map(m => m.id), [...'abcdef']);
  assert.deepEqual([0, 1, 2].map(i => initial.maps.reduce((n, m) => n + m.counts[i], 0)), [129, 162, 136]);
  assert.deepEqual(initial.crossings.map(x => x.key), ['AB', 'BC', 'DE', 'EF']);
  assert.deepEqual(rebuilds(initial), []);
  assert.deepEqual(rechecks(initial), []);

  const archive = candidate(base, ['art-lab/.gdignore'], ['art-lab/README.md'], ['.github/workflows/art-lab.yml']);
  assert.deepEqual(rebuilds(report(archive)), []);
  const source = candidate(archive, ['src/map_root.gd']);
  assert.deepEqual(rebuilds(report(source)), [...'abcdef']);
  const data = git(['show', base + ':maps/d_data.gd']);
  assert.deepEqual(initial.maps[3].waterChanges, []);
  const dry = data.replace('"id": "d_f5", "kind": "stream"', '"id": "d_f5", "kind": "trail"');
  assert.deepEqual(report(candidate(base, ['maps/d_data.gd', dry])).maps[3].waterChanges,
    [{id:'d_f5',from:'stream',to:'trail'}]);
  const view = data.replace('Vector3(95, 6.1, 246), "see"', 'Vector3(96, 6.1, 246), "see"');
  const moved = report(candidate(base, ['maps/d_data.gd', view]));
  assert.deepEqual(rebuilds(moved), ['d']);
  assert.deepEqual(moved.maps[3].viewChanges, ['d_b1']);
  assert.deepEqual(rechecks(moved), ['DE']);
  reject(/출입구 반대쪽/, candidate(base, ['maps/d_data.gd', data.replace('"to": "e"', '"to": "f"')]));

  const sky = ['art/e/Sky.tscn'];
  const shared = ['art/shared/봄 재료.tres'];
  const scene = candidate(base, sky, ['art/e/local/helper.tscn']);
  const valid = report(base, scene);
  assert.deepEqual(valid.added, [sky[0], 'art/e/local/helper.tscn']);
  assert.deepEqual(rechecks(valid), ['DE', 'EF']);
  assert.deepEqual(rechecks(report(base, candidate(base, sky, shared))), ['AB', 'BC', 'DE', 'EF']);

  reject(/40자리/, 'HEAD');
  reject(/40자리/, base, '');
  reject(/신규 아트/, base, base);
  reject(/장면이 없음/, base, candidate(base, shared));
  const invalid = [
    ['maps/e_data.gd'], ['src/map_root.gd', null], ['pieces/e/ground.tscn'], ['art-lab/file'],
    ['art/g/ground.tscn'], ['art/e/sky2.tscn'], ['art/e/player.tscn'], ['art/shared/Player.tscn'],
    ['art/e/local/player.tscn'], ['art/e/ground.tscn', 'x', '100755'],
    ['art/shared/link', '../../maps', '120000'], ['art/e/sub', 'gitlink', '160000'],
    ['art/e/sub\\file'], ['art/e/bad\nname']
  ];
  for (const entry of invalid) {
    reject(/신규 아트/, base, candidate(base, sky, entry));
  }
  reject(/신규 아트/, base, candidate(base, sky, ['art/shared/X'], ['art/shared/x']));
  reject(/신규 아트/, scene, candidate(scene, ['art/a/ground.tscn'], [sky[0], 'edited']));
  console.log('OK · Git · 6 maps · 129 views · 162 see · 136 hide · 4 crossings');
} finally {
  rmSync(cwd, { recursive: true, force: true });
}
