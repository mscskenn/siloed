export interface ReleaseMeta {
  version: string;
  filename: string;
  sizeLabel: string;
  exactBytes: number;
  sha256: string;
  minAndroid: string;
  abi: string;
  localApkRoute: string;
  defaultProdApkUrl: string;
}

export const RELEASE_META: ReleaseMeta = {
  version: '1.1.0',
  filename: 'Siloed-v1.1.0-arm64.apk',
  sizeLabel: '150.7 MB',
  exactBytes: 157970544,
  sha256: '931E13B7D2201DCE5D9B96B85347EFDAE647B069109EC493ADDD2163AC5144CD',
  minAndroid: 'Android 7.0+',
  abi: 'arm64-v8a',
  localApkRoute: '/downloads/siloed-v1.1.0-arm64.apk',
  defaultProdApkUrl:
    'https://github.com/mscskenn/siloed-releases/releases/latest/download/Siloed-v1.1.0-arm64.apk',
};

export interface DevSizeBreakdownItem {
  label: string;
  size: string;
  pct: number;
}

export const DEV_APK_BREAKDOWN: ReadonlyArray<DevSizeBreakdownItem> = [
  { label: 'On-device edge-finding model (DocAligner ONNX)', size: '83.1 MB', pct: 84 },
  { label: 'Local inference runtime (arm64)', size: '28.7 MB', pct: 34 },
  { label: 'Bundled offline text reader (ML Kit Latin)', size: '12.6 MB', pct: 18 },
  { label: 'Page-straightening image library (OpenCV)', size: '9.5 MB', pct: 14 },
];

export function resolveApkUrl(env?: {
  DEV?: boolean;
  VITE_APK_URL?: string;
}): string {
  const configured = env?.VITE_APK_URL?.trim();
  if (configured) {
    return configured;
  }
  if (env?.DEV) {
    return RELEASE_META.localApkRoute;
  }
  return RELEASE_META.defaultProdApkUrl;
}

export function resolveInstallPageUrl(
  origin: string,
  pathname: string,
  siteUrl?: string
): string {
  const cleanedSite = siteUrl?.trim().replace(/\/+$/, '');
  if (cleanedSite) {
    return `${cleanedSite}/#install`;
  }
  const normalizedPath = pathname.endsWith('/') ? pathname : `${pathname}/`;
  return `${origin.replace(/\/+$/, '')}${normalizedPath}#install`;
}

export function isLocalPreviewUrl(url: string): boolean {
  return /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\])(?::\d+)?/i.test(url);
}
