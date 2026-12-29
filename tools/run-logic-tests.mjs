// 在临时目录中为 Node 准备纯逻辑模块，保持 ArkTS 工程的导入路径不变。
import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const engines = [
  'Gomoku', 'Othello', 'DotsAndBoxes', 'DotsMap',
  'Airplanes', 'PoisonCandy', 'ToneMatch', 'ToneScoreCore',
];
const suites = [
  'logic-tests', 'othello-tests', 'dots-tests', 'planes-tests',
  'tone-tests', 'poison-tests', 'tone-score-vectors',
];

if (!process.features.typescript) {
  console.error('请使用支持直接运行 TypeScript 的 Node.js，例如 Node.js 24。');
  process.exit(1);
}

const dir = mkdtempSync(join(tmpdir(), 'harmony-logic-'));
try {
  writeFileSync(join(dir, 'package.json'), '{"type":"module"}\n');
  for (const name of engines) {
    const src = new URL(`../entry/src/main/ets/game/${name}.ets`, import.meta.url);
    const code = readFileSync(src, 'utf8').replace("from './ToneMatch'", "from './ToneMatch.ts'");
    writeFileSync(join(dir, name + '.ts'), code);
  }

  const failed = [];
  for (const name of suites) {
    const file = name + '.ts';
    copyFileSync(new URL(file, import.meta.url), join(dir, file));
    console.log(`\n=== ${name} ===`);
    const result = spawnSync(process.execPath, [file], { cwd: dir, stdio: 'inherit' });
    if (result.error) throw result.error;
    if (result.status !== 0) failed.push(name);
  }
  if (failed.length) {
    console.error('失败的测试组', failed.join(', '));
    process.exitCode = 1;
  }
} finally {
  rmSync(dir, { recursive: true, force: true, maxRetries: 3 });
}
