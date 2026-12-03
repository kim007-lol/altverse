"use client";

import Link from "next/link";
import type { ReactNode } from "react";
import {
  Shield,
  Lock,
  UserCheck,
  FileText,
  Trash2,
  Mail,
  ExternalLink,
  ArrowLeft,
  CheckCircle2,
  Database,
  Smartphone,
  CreditCard,
  AlertTriangle,
} from "lucide-react";
import { LanguageSwitcher } from "@/components/shared/language-switcher";
import { AccountDeletionForm } from "@/components/shared/account-deletion-form";
import { useTranslation } from "@/lib/use-translation";

export function LegalPage({
  title,
  children,
}: {
  title: string;
  children: ReactNode;
}) {
  const { legal } = useTranslation();
  return (
    <main className="mx-auto w-full max-w-3xl px-4 py-8 sm:py-12">
      <div className="flex items-center justify-between gap-3">
        <Link href="/" className="text-sm font-semibold underline">
          {legal.common.backToHome}
        </Link>
        <LanguageSwitcher variant="compact" />
      </div>
      <article className="pop-card mt-4 space-y-5 p-5 text-sm leading-relaxed sm:p-8 [&_h2]:font-display [&_h2]:text-base [&_h2]:font-bold [&_section]:space-y-2">
        <h1 className="font-display text-2xl font-extrabold sm:text-3xl">
          {title}
        </h1>
        {children}
      </article>
    </main>
  );
}

export function TermsPageView() {
  const { legal } = useTranslation();
  const t = legal.terms;
  return (
    <LegalPage title={t.title}>
      {t.sections.map((sec, idx) => (
        <section key={idx}>
          <h2>{sec.heading}</h2>
          <p>{sec.body}</p>
        </section>
      ))}
      <section>
        <h2>{t.supportHeading}</h2>
        <p>
          {t.supportBodyPrefix}
          <a
            href="mailto:support@altverse.web.id"
            className="underline break-all"
          >
            support@altverse.web.id
          </a>
          {t.supportBodySuffix}
        </p>
      </section>
      <nav
        aria-label={legal.common.serviceDocuments}
        className="flex flex-wrap gap-4 underline"
      >
        <Link href="/eula">{legal.common.eula}</Link>
        <Link href="/privacy">{legal.common.privacyPolicy}</Link>
        <Link href="/delete-account">{legal.common.deleteAccount}</Link>
      </nav>
    </LegalPage>
  );
}

export function EulaPageView() {
  const { legal } = useTranslation();
  const e = legal.eula;
  return (
    <LegalPage title={e.title}>
      {e.sections.map((sec, idx) => (
        <section key={idx}>
          <h2>{sec.heading}</h2>
          <p>{sec.body}</p>
        </section>
      ))}
      <section>
        <h2>{e.moderationHeading}</h2>
        <p>
          {e.moderationBodyPrefix}
          <a
            href="mailto:support@altverse.web.id"
            className="underline break-all"
          >
            support@altverse.web.id
          </a>
          {e.moderationBodySuffix}
        </p>
      </section>
      <nav
        aria-label={legal.common.serviceDocuments}
        className="flex flex-wrap gap-4 underline"
      >
        <Link href="/terms">{legal.common.termsOfService}</Link>
        <Link href="/privacy">{legal.common.privacyPolicy}</Link>
      </nav>
    </LegalPage>
  );
}

export function DeleteAccountPageView() {
  const { legal } = useTranslation();
  const d = legal.deleteAccount;
  return (
    <LegalPage title={d.title}>
      <section>
        <h2>{d.howToHeading}</h2>
        <p>{d.howToBody}</p>
      </section>
      <section>
        <h2>{d.dataAfterHeading}</h2>
        <p>{d.dataAfterParagraph1}</p>
        <p>{d.dataAfterParagraph2}</p>
      </section>
      <AccountDeletionForm />
      <section>
        <h2>{d.supportHeading}</h2>
        <p>
          {d.supportBodyPrefix}
          <a
            href="mailto:privacy@altverse.web.id"
            className="underline break-all"
          >
            privacy@altverse.web.id
          </a>
          {d.supportBodySuffix}
        </p>
        <Link href="/privacy" className="underline">
          {legal.common.privacyPolicy}
        </Link>
      </section>
    </LegalPage>
  );
}

export function PrivacyPolicyPageView() {
  const { legal } = useTranslation();
  const p = legal.privacy;
  const contactEmail = "privacy@altverse.web.id";
  const supportEmail = "support@altverse.web.id";

  return (
    <div className="min-h-screen bg-[#0D0D12] text-[#F3F1EC] selection:bg-[#FF5A3C] selection:text-white pb-20">
      <header className="sticky top-0 z-40 bg-[#14141E]/90 backdrop-blur-md border-b-2 border-[#242436] px-4 py-3.5">
        <div className="max-w-4xl mx-auto flex items-center justify-between gap-3">
          <Link
            href="/"
            className="flex items-center gap-2.5 font-display font-black text-lg text-white hover:opacity-90 transition-opacity"
          >
            <div className="w-8 h-8 rounded-xl bg-[#FF5A3C] border-2 border-[#1D1611] flex items-center justify-center font-black text-sm shadow-[2px_2px_0px_#1D1611]">
              AU
            </div>
            <span>
              Alt<span className="text-[#FFC837]">Verse</span>
            </span>
          </Link>
          <div className="flex items-center gap-2.5">
            <LanguageSwitcher variant="compact" />
            <Link
              href="/"
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold text-[#A4A4B8] hover:text-white hover:bg-white/5 transition-colors"
            >
              <ArrowLeft className="w-3.5 h-3.5" />
              <span>{legal.common.backToHome}</span>
            </Link>
          </div>
        </div>
      </header>

      <section className="px-4 pt-10 pb-8 bg-gradient-to-b from-[#181826] to-[#0D0D12] border-b border-[#242436]">
        <div className="max-w-4xl mx-auto">
          <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-[#FF5A3C]/10 border border-[#FF5A3C]/30 text-[#FF7B61] text-xs font-black tracking-wider uppercase mb-4">
            <Shield className="w-3.5 h-3.5" />
            <span>{p.badge}</span>
          </div>
          <h1 className="text-3xl sm:text-4xl font-display font-black text-white tracking-tight mb-3">
            {p.title}
          </h1>
          <p className="text-sm sm:text-base text-[#A4A4B8] leading-relaxed max-w-2xl mb-4">
            {p.heroDescPrefix}
            <strong className="text-white">AltVerse (Alternative Universe)</strong>{" "}
            (package:{" "}
            <code className="px-1.5 py-0.5 rounded bg-black/40 text-[#FFC837] font-mono text-xs">
              com.altverse.app
            </code>
            ){p.heroDescMid}
            <strong className="text-white">altverse.web.id</strong>
            {p.heroDescSuffix}
          </p>
          <div className="flex flex-wrap items-center gap-y-2 gap-x-6 text-xs text-[#8E8EA6]">
            <span>
              {p.metaAppLabel}{" "}
              <strong className="text-[#F3F1EC]">
                AltVerse (Alternative Universe)
              </strong>
            </span>
            <span>
              {p.metaPackageLabel}{" "}
              <strong className="text-[#FFC837]">com.altverse.app</strong>
            </span>
            <span>
              {p.metaUpdatedLabel}{" "}
              <strong className="text-[#F3F1EC]">{p.lastUpdated}</strong>
            </span>
          </div>
        </div>
      </section>

      <main className="max-w-4xl mx-auto px-4 pt-8">
        <div className="p-5 rounded-2xl bg-[#1A1A28] border-2 border-[#2F2F45] shadow-[4px_4px_0px_#14141E] mb-10">
          <h2 className="text-sm font-black uppercase tracking-wider text-[#FFC837] mb-3 flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-[#10B981]" />
            {p.highlightsTitle}
          </h2>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs text-[#CBCBD9]">
            {p.highlights.map((hl, idx) => (
              <div
                key={idx}
                className="p-3 rounded-xl bg-black/30 border border-white/5"
              >
                <strong className="block text-white mb-1">{hl.title}</strong>
                {hl.desc}
              </div>
            ))}
          </div>
        </div>

        <div className="space-y-10 text-sm leading-relaxed text-[#CBCBD9]">
          <section id="pendahuluan" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                1
              </span>
              {p.sec1.title}
            </h2>
            <p>
              {p.sec1.p1Prefix}
              <code className="text-[#FFC837]">com.altverse.app</code>
              {p.sec1.p1Suffix}
            </p>
            <p>{p.sec1.p2}</p>
          </section>

          <section id="data-yang-dikumpulkan" className="space-y-4">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                2
              </span>
              {p.sec2.title}
            </h2>
            <p>{p.sec2.intro}</p>

            <div className="space-y-3">
              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <UserCheck className="w-4 h-4 text-[#FF5A3C]" />
                  <span>{p.sec2.boxA.title}</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  {p.sec2.boxA.items.map((item, idx) => (
                    <li key={idx}>{item}</li>
                  ))}
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <Lock className="w-4 h-4 text-[#FFC837]" />
                  <span>{p.sec2.boxB.title}</span>
                </div>
                <p className="text-xs text-[#A4A4B8]">{p.sec2.boxB.intro}</p>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  {p.sec2.boxB.items.map((item, idx) => (
                    <li key={idx}>{item}</li>
                  ))}
                  <li>
                    <strong className="text-white">{p.sec2.boxB.noteLabel}</strong>{" "}
                    {p.sec2.boxB.noteText}
                  </li>
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <CreditCard className="w-4 h-4 text-[#10B981]" />
                  <span>{p.sec2.boxC.title}</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  <li>{p.sec2.boxC.item1}</li>
                  <li>
                    {p.sec2.boxC.item2Prefix}
                    <strong>{p.sec2.boxC.item2Strong}</strong>
                    {p.sec2.boxC.item2Suffix}
                  </li>
                  <li>{p.sec2.boxC.item3}</li>
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <FileText className="w-4 h-4 text-[#38BDF8]" />
                  <span>{p.sec2.boxD.title}</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  {p.sec2.boxD.items.map((item, idx) => (
                    <li key={idx}>{item}</li>
                  ))}
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <Smartphone className="w-4 h-4 text-[#A78BFA]" />
                  <span>{p.sec2.boxE.title}</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  {p.sec2.boxE.items.map((item, idx) => (
                    <li key={idx}>{item}</li>
                  ))}
                </ul>
              </div>
            </div>
          </section>

          <section id="tujuan-penggunaan" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                3
              </span>
              {p.sec3.title}
            </h2>
            <p>{p.sec3.intro}</p>
            <ul className="list-disc list-inside space-y-1.5 pl-2">
              {p.sec3.items.map((item, idx) => (
                <li key={idx}>
                  <strong className="text-white">{item.label}</strong>{" "}
                  {item.text}
                </li>
              ))}
            </ul>
          </section>

          <section id="pihak-ketiga" className="space-y-4">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                4
              </span>
              {p.sec4.title}
            </h2>
            <p>{p.sec4.intro}</p>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
              {p.sec4.cards.map((card, idx) => (
                <div
                  key={idx}
                  className="p-3.5 rounded-xl bg-[#14141E] border border-[#242436] space-y-1"
                >
                  <div className="flex items-center justify-between text-white font-bold">
                    <span>{card.name}</span>
                    <ExternalLink className="w-3 h-3 text-[#A4A4B8]" />
                  </div>
                  <p className="text-[#8E8EA6]">{card.desc}</p>
                  <a
                    href={card.href}
                    target="_blank"
                    rel="noreferrer"
                    className="text-[#FF5A3C] hover:underline inline-block pt-1"
                  >
                    {card.linkLabel}
                  </a>
                </div>
              ))}
            </div>
          </section>

          <section
            id="penghapusan-akun"
            className="p-5 rounded-2xl bg-[#1F1714] border-2 border-[#FF5A3C]/40 space-y-3 shadow-[4px_4px_0px_#14141E]"
          >
            <div className="flex items-center gap-2 text-[#FF5A3C] font-black uppercase tracking-wider text-sm">
              <Trash2 className="w-4 h-4" />
              <span>{p.sec5.title}</span>
            </div>
            <p className="text-white font-medium">{p.sec5.lead}</p>
            <div className="space-y-2 text-xs text-[#CBCBD9]">
              <p>
                <strong className="text-white">{p.sec5.stepsHeading}</strong>
              </p>
              <ol className="list-decimal list-inside space-y-1.5 pl-2 text-[#A4A4B8]">
                <li>
                  <strong className="text-white">{p.sec5.step1Label}</strong>{" "}
                  {p.sec5.step1Text}
                </li>
                <li>
                  <strong className="text-white">{p.sec5.step2Label}</strong>{" "}
                  {p.sec5.step2Prefix}
                  <a
                    href={`mailto:${contactEmail}`}
                    className="text-[#FF5A3C] font-bold underline"
                  >
                    {contactEmail}
                  </a>
                  {p.sec5.step2Or}
                  <a
                    href={`mailto:${supportEmail}`}
                    className="text-[#FF5A3C] font-bold underline"
                  >
                    {supportEmail}
                  </a>
                  {p.sec5.step2Suffix}
                </li>
              </ol>
              <p className="pt-2 text-[#8E8EA6]">
                <strong className="text-white">{p.sec5.retentionLabel}</strong>{" "}
                {p.sec5.retentionPrefix}
                <strong className="text-white">{p.sec5.retentionStrong}</strong>
                {p.sec5.retentionSuffix}
              </p>
            </div>
          </section>

          <section id="perlindungan-anak" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                6
              </span>
              {p.sec6.title}
            </h2>
            <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] flex items-start gap-3">
              <AlertTriangle className="w-5 h-5 text-[#FFC837] shrink-0 mt-0.5" />
              <div className="text-xs space-y-1 text-[#CBCBD9]">
                <p>{p.sec6.p1}</p>
                <p className="text-[#8E8EA6]">
                  {p.sec6.p2Prefix}
                  <code className="text-[#FFC837]">{contactEmail}</code>
                  {p.sec6.p2Suffix}
                </p>
              </div>
            </div>
          </section>

          <section id="keamanan-data" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                7
              </span>
              {p.sec7.title}
            </h2>
            <p>{p.sec7.intro}</p>
            <ul className="list-disc list-inside space-y-1 pl-2 text-xs text-[#A4A4B8]">
              {p.sec7.items.map((item, idx) => (
                <li key={idx}>{item}</li>
              ))}
            </ul>
          </section>

          <section id="perubahan-kebijakan" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                8
              </span>
              {p.sec8.title}
            </h2>
            <p>{p.sec8.body}</p>
          </section>

          <section
            id="kontak-kami"
            className="space-y-4 pt-4 border-t border-[#242436]"
          >
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                9
              </span>
              {p.sec9.title}
            </h2>
            <p>{p.sec9.intro}</p>
            <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2 text-xs">
              <div className="flex items-center gap-2 text-white">
                <Database className="w-4 h-4 text-[#FF5A3C]" />
                <span>
                  {p.sec9.devLabel} <strong>{p.sec9.devValue}</strong>
                </span>
              </div>
              <div className="flex items-center gap-2 text-white">
                <Mail className="w-4 h-4 text-[#FFC837]" />
                <span>
                  {p.sec9.privacyEmailLabel}{" "}
                  <a
                    href={`mailto:${contactEmail}`}
                    className="text-[#FF5A3C] hover:underline font-bold"
                  >
                    {contactEmail}
                  </a>
                </span>
              </div>
              <div className="flex items-center gap-2 text-white">
                <Mail className="w-4 h-4 text-[#10B981]" />
                <span>
                  {p.sec9.supportEmailLabel}{" "}
                  <a
                    href={`mailto:${supportEmail}`}
                    className="text-[#FF5A3C] hover:underline font-bold"
                  >
                    {supportEmail}
                  </a>
                </span>
              </div>
              <div className="flex items-center gap-2 text-white">
                <ExternalLink className="w-4 h-4 text-[#38BDF8]" />
                <span>
                  {p.sec9.websiteLabel}{" "}
                  <a
                    href="https://altverse.web.id"
                    className="text-[#FFC837] hover:underline font-bold"
                  >
                    https://altverse.web.id
                  </a>
                </span>
              </div>
              <div className="text-[#8E8EA6] pt-1">{p.sec9.locationText}</div>
            </div>
          </section>
        </div>
      </main>

      <footer className="max-w-4xl mx-auto px-4 mt-16 pt-6 border-t border-[#242436] text-xs text-[#8E8EA6] flex flex-col sm:flex-row items-center justify-between gap-4">
        <div>
          &copy; {new Date().getFullYear()} AltVerse (Alternative Universe).{" "}
          {legal.common.allRightsReserved}
        </div>
        <div className="flex items-center gap-4">
          <Link href="/" className="hover:text-white transition-colors">
            {legal.common.home}
          </Link>
          <Link href="/privacy" className="text-white font-bold">
            {legal.common.privacyPolicy}
          </Link>
          <Link href="/terms" className="hover:text-white transition-colors">
            {legal.common.termsOfService}
          </Link>
          <Link href="/eula" className="hover:text-white transition-colors">
            {legal.common.eulaShort}
          </Link>
          <Link href="/login" className="hover:text-white transition-colors">
            {legal.common.signIn}
          </Link>
          <Link href="/register" className="hover:text-white transition-colors">
            {legal.common.signUp}
          </Link>
        </div>
      </footer>
    </div>
  );
}
