// Business-flow harnesses select a locale explicitly and use the real copy and
// formatters. This does not change the application's default locale.
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const modules = new Map();

function load(relative) {
  const file = path.resolve(__dirname, '../../lib/i18n', relative + '.ts');
  if (modules.has(file)) return modules.get(file);
  const exports = {};
  modules.set(file, exports);
  const source = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS },
  }).outputText;
  new Function('require', 'exports', source)((name) => {
    if (!/^\.\/[a-z-]+(\.ts)?$/.test(name)) throw new Error('Unexpected locale dependency: ' + name);
    return load(name.slice(2).replace(/\.ts$/, ''));
  }, exports);
  return exports;
}

const i18n = load('index');
exports.translationFixture = (locale = 'id') => ({
  locale,
  t: i18n.getDictionary(locale),
  legal: i18n.getLegalDictionary(locale),
  isEn: locale === 'en',
  isId: locale === 'id',
  tr: (en, id) => locale === 'id' ? id : en,
  formatNumber: (value) => i18n.formatNumber(value, locale),
  formatCompactNumber: (value) => i18n.formatCompactNumber(value, locale),
  formatCurrencyIDR: (value) => i18n.formatCurrencyIDR(value, locale),
  formatDate: (value, options) => i18n.formatDate(value, locale, options),
  formatDateTime: (value, options) => i18n.formatDateTime(value, locale, options),
});
