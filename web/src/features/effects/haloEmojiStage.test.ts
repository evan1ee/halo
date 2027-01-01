// @vitest-environment node
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { describe, expect, it } from 'vitest';
import { EFFECT_CATALOG } from '@/domain/interactive/effect';
import manifest from '../../../vendor/halo-emoji/manifest.json';
import { unpackEngine } from './haloEmojiStage';

const assets = `public/halo-emoji/${manifest.digest}`;

describe('the vendored Halo Emoji engine', () => {
  it('is the version the iOS app pins, so both platforms play the same show', () => {
    const pin = /halo-emoji\.git", exact: "([^"]+)"/.exec(readFileSync('../ios/Packages/HaloApple/Package.swift', 'utf8'));
    expect(manifest.version).toBe(pin?.[1]);
  });

  it('was built from the sources it was packed with', () => {
    expect(manifest.outdated).toEqual([]);
  });

  it('comes with one set of assets and a recipe for every effect in the catalogue', () => {
    expect(readdirSync('public/halo-emoji').sort()).toEqual([manifest.digest, 'manifest.json'].sort());
    expect(existsSync(`${assets}/halo.wasm.gz`)).toBe(true);
    const files = JSON.parse(readFileSync(`${assets}/res/files.json`, 'utf8')) as string[];
    for (const { id } of EFFECT_CATALOG) expect(files).toContain(`CatalogueV5/${id}.v5.json`);
  });
});

describe('unpackEngine', () => {
  const engine = Uint8Array.from([0, 0x61, 0x73, 0x6d, 1, 0, 0, 0]);

  it('reads the engine whether or not the server already unpacked it', async () => {
    for (const body of [new Uint8Array(gzipSync(engine)), engine]) {
      const unpacked = await unpackEngine(new Response(body));
      expect(new Uint8Array(await unpacked.arrayBuffer())).toEqual(engine);
      expect(unpacked.headers.get('content-type')).toBe('application/wasm');
    }
  });
});
