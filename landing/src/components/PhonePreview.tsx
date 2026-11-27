import { useState } from 'react';
import { COPY, formatDocCount, type Lang } from '../data/copy';

export interface PhonePreviewProps {
  lang: Lang;
  onLangChange: (lang: Lang) => void;
}

type FilterKey = 'all' | '2025' | 'bills';

interface SampleDoc {
  id: string;
  title: string;
  tagEn: string;
  tagTl: string;
  dateEn: string;
  dateTl: string;
  total?: string;
  year: string;
  isBill: boolean;
  toneClass: 'is-electric' | 'is-payment' | 'is-warranty';
}

const SAMPLE_DOCS: ReadonlyArray<SampleDoc> = [
  {
    id: 'meralco',
    title: 'Meralco Bill',
    tagEn: 'Electric Bill',
    tagTl: 'Bill sa Kuryente',
    dateEn: 'Aug 14, 2025 · 1 page',
    dateTl: 'Ago 14, 2025 · 1 pahina',
    total: '₱3,820.50',
    year: '2025',
    isBill: true,
    toneClass: 'is-electric',
  },
  {
    id: 'gcash',
    title: 'GCash Receipt',
    tagEn: 'Payment',
    tagTl: 'Bayad',
    dateEn: 'Aug 1, 2025 · 1 page',
    dateTl: 'Ago 1, 2025 · 1 pahina',
    total: '₱1,450.00',
    year: '2025',
    isBill: false,
    toneClass: 'is-payment',
  },
  {
    id: 'warranty',
    title: 'Appliance Warranty',
    tagEn: 'Warranty',
    tagTl: 'Garantiya',
    dateEn: 'Nov 12, 2024 · 2 pages',
    dateTl: 'Nob 12, 2024 · 2 pahina',
    year: '2024',
    isBill: false,
    toneClass: 'is-warranty',
  },
];

export function PhonePreview({ lang, onLangChange }: PhonePreviewProps) {
  const [filter, setFilter] = useState<FilterKey>('all');
  const [largeText, setLargeText] = useState(false);
  const t = COPY[lang].usability;

  const visibleDocs = SAMPLE_DOCS.filter((doc) => {
    if (filter === '2025') return doc.year === '2025';
    if (filter === 'bills') return doc.isBill;
    return true;
  });

  return (
    <section className="band-vellum section-pad" aria-labelledby="usability-heading">
      <div className="container split-grid">
        <div>
          <p className="kicker">{t.kicker}</p>
          <h2 id="usability-heading" className="serif-h2">
            {t.title}
          </h2>
          <p className="lead">{t.lead}</p>

          <ul className="usability-points">
            {t.points.map((point) => (
              <li className="usability-point" key={point.title}>
                <strong>{point.title}</strong>
                <span>{point.body}</span>
              </li>
            ))}
          </ul>
        </div>

        <div className="phone-shell">
          <div className="phone-controls">
            <div className="segmented" role="group" aria-label="Preview language">
              <button
                type="button"
                aria-pressed={lang === 'en'}
                onClick={() => onLangChange('en')}
              >
                English
              </button>
              <button
                type="button"
                aria-pressed={lang === 'tl'}
                onClick={() => onLangChange('tl')}
              >
                Tagalog
              </button>
            </div>

            <div className="segmented" role="group" aria-label="Preview text size">
              <button
                type="button"
                aria-pressed={!largeText}
                onClick={() => setLargeText(false)}
              >
                {t.textNormal}
              </button>
              <button
                type="button"
                aria-pressed={largeText}
                onClick={() => setLargeText(true)}
              >
                {t.textLarge}
              </button>
            </div>
          </div>

          <div
            className="phone-viewport"
            data-testid="phone-preview-viewport"
            data-text-scale={largeText ? 'large' : 'normal'}
          >
            <div className="phone-topbar">
              <h3 className="phone-title">{t.phoneTitle}</h3>
              <span className="phone-lock-pill">{t.phoneLock}</span>
            </div>

            <div className="phone-chips" role="group" aria-label="Filter documents">
              <button
                type="button"
                className="phone-chip"
                aria-pressed={filter === 'all'}
                onClick={() => setFilter('all')}
              >
                {t.filterAll}
              </button>
              <button
                type="button"
                className="phone-chip"
                aria-pressed={filter === '2025'}
                onClick={() => setFilter('2025')}
              >
                {t.filter2025}
              </button>
              <button
                type="button"
                className="phone-chip"
                aria-pressed={filter === 'bills'}
                onClick={() => setFilter('bills')}
              >
                {t.filterBills}
              </button>
            </div>

            <p className="phone-count">
              {formatDocCount(lang, visibleDocs.length)} · {t.sortSuffix}
            </p>

            <div className="phone-grid">
              {visibleDocs.map((doc) => (
                <article className="phone-doc-card" key={doc.id}>
                  <div className={`phone-thumb ${doc.toneClass}`}>
                    <span className="phone-tag">
                      {lang === 'tl' ? doc.tagTl : doc.tagEn}
                    </span>
                  </div>
                  <div className="phone-doc-title">{doc.title}</div>
                  <div className="phone-doc-meta">
                    {lang === 'tl' ? doc.dateTl : doc.dateEn}
                  </div>
                  {doc.total && (
                    <div className="phone-doc-meta mono">{doc.total}</div>
                  )}
                </article>
              ))}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
