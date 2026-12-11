'use strict';

const { createHash } = require('node:crypto');
const { createReadStream } = require('node:fs');
const { readFile, stat, writeFile } = require('node:fs/promises');
const { join } = require('node:path');

async function main() {
  const [directory, tag, buildNumber, version, changelogFile] = process.argv.slice(2);
  const versionCode = Number(buildNumber);
  if (!directory || !/^(continuous|v\d+(?:\.\d+)+)$/.test(tag) ||
      !Number.isSafeInteger(versionCode) || versionCode <= 0 || !version) {
    throw new Error('Usage: build_android_update_manifest.js <directory> <tag> <versionCode> <version> [changelog]');
  }

  const assets = {};
  for (const architecture of ['universal', 'arm64-v8a', 'armeabi-v7a']) {
    const suffix = architecture === 'universal' ? '' : `-${architecture}`;
    const file = join(directory, `skyengine-${tag}${suffix}.apk`);
    const { size } = await stat(file);
    if (size <= 0) throw new Error(`Empty APK: ${file}`);
    const hash = createHash('sha256');
    for await (const chunk of createReadStream(file)) hash.update(chunk);
    assets[architecture] = { size, sha256: hash.digest('hex') };
  }

  let changelog = '';
  if (changelogFile) {
    const lines = (await readFile(changelogFile, 'utf8')).split(/\r?\n/);
    const heading = lines.findIndex(line => line.startsWith(`## ${tag} `) || line === `## ${tag}`);
    if (heading !== -1) {
      const next = lines.findIndex((line, index) => index > heading && line.startsWith('## '));
      changelog = lines.slice(heading + 1, next === -1 ? undefined : next).join('\n').trim().slice(0, 4000);
    }
  }

  const manifest = { tag, version, versionCode, changelog, assets };
  await writeFile(join(directory, 'update.json'), `${JSON.stringify(manifest, null, 2)}\n`);
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
