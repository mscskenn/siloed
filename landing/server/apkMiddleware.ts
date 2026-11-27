import fs from 'node:fs';
import type { IncomingMessage, ServerResponse } from 'node:http';

export const APK_ROUTE = '/downloads/siloed-v1.0.0-arm64.apk';
export const APK_DOWNLOAD_NAME = 'Siloed-v1.0.0-arm64.apk';

export type ApkMiddlewareFn = (
  req: IncomingMessage,
  res: ServerResponse,
  next: (err?: unknown) => void
) => void;

export function createApkMiddleware(apkPath: string): ApkMiddlewareFn {
  return (req, res, next) => {
    const reqPath = (req.url ?? '').split('?')[0];
    if (reqPath !== APK_ROUTE) {
      next();
      return;
    }

    if (!fs.existsSync(apkPath)) {
      res.statusCode = 404;
      res.setHeader('Content-Type', 'text/plain; charset=utf-8');
      res.end('Signed release APK not found at expected build output path.');
      return;
    }

    const stat = fs.statSync(apkPath);
    res.statusCode = 200;
    res.setHeader('Content-Type', 'application/vnd.android.package-archive');
    res.setHeader(
      'Content-Disposition',
      `attachment; filename="${APK_DOWNLOAD_NAME}"`
    );
    res.setHeader('Content-Length', stat.size);
    res.setHeader('Cache-Control', 'no-store');

    if (req.method === 'HEAD') {
      res.end();
      return;
    }

    const stream = fs.createReadStream(apkPath);
    stream.on('error', () => {
      if (!res.headersSent) {
        res.statusCode = 500;
        res.end('Failed to stream APK');
      } else {
        res.end();
      }
    });
    stream.pipe(res);
  };
}
