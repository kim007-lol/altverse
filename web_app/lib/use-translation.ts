"use client";

import {
  formatCompactNumber,
  formatCurrencyIDR,
  formatDate,
  formatDateTime,
  formatNumber,
  getDictionary,
  getLegalDictionary,
  type Locale,
} from "./i18n";
import { useLanguageStore } from "./language-store";

export function useTranslation() {
  const locale = useLanguageStore((s) => s.locale);
  const setLocale = useLanguageStore((s) => s.setLocale);
  const toggleLocale = useLanguageStore((s) => s.toggleLocale);
  const t = getDictionary(locale);
  const legal = getLegalDictionary(locale);

  return {
    locale,
    setLocale,
    toggleLocale,
    t,
    legal,
    isEn: locale === "en",
    isId: locale === "id",
    tr: (enText: string, idText: string) => (locale === "id" ? idText : enText),
    formatNumber: (n: number | string | null | undefined) =>
      formatNumber(n, locale),
    formatCompactNumber: (n: number | string | null | undefined) =>
      formatCompactNumber(n, locale),
    formatCurrencyIDR: (n: number | string | null | undefined) =>
      formatCurrencyIDR(n, locale),
    formatDate: (
      d: string | number | Date | null | undefined,
      options?: Intl.DateTimeFormatOptions
    ) => formatDate(d, locale, options),
    formatDateTime: (
      d: string | number | Date | null | undefined,
      options?: Intl.DateTimeFormatOptions
    ) => formatDateTime(d, locale, options),
  };
}

export type { Locale };
