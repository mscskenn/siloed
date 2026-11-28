import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { describe, expect, it, vi } from 'vitest';
import {
  RELEASE_META,
  isLocalPreviewUrl,
  resolveApkUrl,
  resolveInstallPageUrl,
} from '../release';
import { COPY, formatDocCount } from '../copy';
import { createApkMiddleware } from '../../../server/apkMiddleware';

describe('RELEASE_META & URL resolution', () => {
  it('pins the authoritative 314ddd0 v1.1.0 release APK byte size and SHA-256', () => {
    expect(RELEASE_META.exactBytes).toBe(157970544);
    expect(RELEASE_META.sha256).toBe(
      '931E13B7D2201DCE5D9B96B85347EFDAE647B069109EC493ADDD2163AC5144CD'
    );
    expect(RELEASE_META.filename).toBe('Siloed-v1.1.0-arm64.apk');
  });

  it('resolves local dev route, explicit VITE_APK_URL, and production fallback', () => {
    expect(resolveApkUrl({ DEV: true })).toBe('/downloads/siloed-v1.1.0-arm64.apk');
    expect(
      resolveApkUrl({ DEV: false, VITE_APK_URL: 'https://example.com/Siloed.apk' })
    ).toBe('https://example.com/Siloed.apk');
    expect(resolveApkUrl({ DEV: false })).toBe(RELEASE_META.defaultProdApkUrl);
  });

  it('resolves the mobile install QR URL and detects localhost preview URLs', () => {
    expect(resolveInstallPageUrl('https://john.dev', '/siloed/', undefined)).toBe(
      'https://john.dev/siloed/#install'
    );
    expect(
      resolveInstallPageUrl('http://localhost:4173', '/', 'https://siloed.app')
    ).toBe('https://siloed.app/#install');
    expect(isLocalPreviewUrl('http://localhost:4173/#install')).toBe(true);
    expect(isLocalPreviewUrl('https://siloed.app/#install')).toBe(false);
  });
});

describe('COPY bilingual catalog & privacy audit', () => {
  it('formats English singular/plural and avoids broken Tagalog ICU plurals', () => {
    expect(formatDocCount('en', 1)).toBe('1 document');
    expect(formatDocCount('en', 3)).toBe('3 documents');
    expect(formatDocCount('tl', 1)).toBe('1 dokumento');
    expect(formatDocCount('tl', 2)).toBe('2 dokumento');
    expect(formatDocCount('tl', 12)).toBe('12 dokumento');
  });

  it('contains zero private shop names, family device names, or unmasked account numbers', () => {
    const serialized = JSON.stringify(COPY);
    expect(serialized).not.toMatch(/fung'?s/i);
    expect(serialized).not.toMatch(/honor\s*x9c/i);
    expect(serialized).not.toMatch(/e410/i);
    expect(serialized).not.toMatch(/\bdad\b|\bfather\b/i);
    expect(serialized).not.toMatch(/\b\d{4}-\d{4}-\d{2}\b/);
  });
});

describe('createApkMiddleware', () => {
  it('returns 404 cleanly when the local APK file is missing', () => {
    const mw = createApkMiddleware(path.join(os.tmpdir(), 'does-not-exist-siloed.apk'));
    const headers: Record<string, string | number> = {};
    const res = {
      statusCode: 200,
      setHeader: vi.fn((k: string, v: string | number) => {
        headers[k] = v;
      }),
      end: vi.fn(),
    } as unknown as ServerResponse;
    const req = {
      url: '/downloads/siloed-v1.1.0-arm64.apk',
      method: 'HEAD',
    } as IncomingMessage;
    const next = vi.fn();

    mw(req, res, next);

    expect(res.statusCode).toBe(404);
    expect(res.end).toHaveBeenCalled();
    expect(next).not.toHaveBeenCalled();
  });

  it('serves Android APK headers and exact Content-Length on HEAD', () => {
    const tmpFile = path.join(os.tmpdir(), `siloed-test-${Date.now()}.apk`);
    fs.writeFileSync(tmpFile, Buffer.from('PK\x03\x04test-apk-bytes'));
    try {
      const mw = createApkMiddleware(tmpFile);
      const headers: Record<string, string | number> = {};
      const res = {
        statusCode: 200,
        setHeader: vi.fn((k: string, v: string | number) => {
          headers[k] = v;
        }),
        end: vi.fn(),
      } as unknown as ServerResponse;
      const req = {
        url: '/downloads/siloed-v1.1.0-arm64.apk',
        method: 'HEAD',
      } as IncomingMessage;
      const next = vi.fn();

      mw(req, res, next);

      expect(res.statusCode).toBe(200);
      expect(headers['Content-Type']).toBe('application/vnd.android.package-archive');
      expect(headers['Content-Disposition']).toBe(
        'attachment; filename="Siloed-v1.1.0-arm64.apk"'
      );
      expect(headers['Content-Length']).toBe(18);
      expect(res.end).toHaveBeenCalled();
    } finally {
      fs.unlinkSync(tmpFile);
    }
  });
});
