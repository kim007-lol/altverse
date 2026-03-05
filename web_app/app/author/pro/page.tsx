"use client";

import React, { useEffect, useRef, useState } from "react";
import {
  Sparkles,
  CheckCircle2,
  Smartphone,
  Coins,
  Award,
  Crown,
  Check,
  ShieldCheck,
  Zap,
  Clock,
  ArrowRight,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { QrisPaymentModal } from "@/components/shared/qris-payment-modal";
import { apiGet, apiPost } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { formatRupiah, isUploadedProofUrl } from "@/lib/qris-helper";
import { useTranslation } from "@/lib/use-translation";

interface ProPackage {
  id: string;
  name: string;
  duration_days: number;
  price_idr: number;
  monthly_equivalent_idr: number;
  badge: string;
  is_lifetime: boolean;
}

export default function AuthorProPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, locale, formatDate } = useTranslation();

  const defaultProPackages: ProPackage[] = [
    {
      id: "pro_1m",
      name: t.authorPro.pkg1mName,
      duration_days: 30,
      price_idr: 29000,
      monthly_equivalent_idr: 29000,
      badge: t.authorPro.pkg1mBadge,
      is_lifetime: false,
    },
    {
      id: "pro_3m",
      name: t.authorPro.pkg3mName,
      duration_days: 90,
      price_idr: 75000,
      monthly_equivalent_idr: 25000,
      badge: t.authorPro.pkg3mBadge,
      is_lifetime: false,
    },
    {
      id: "pro_12m",
      name: t.authorPro.pkg12mName,
      duration_days: 365,
      price_idr: 249000,
      monthly_equivalent_idr: 20750,
      badge: t.authorPro.pkg12mBadge,
      is_lifetime: false,
    },
    {
      id: "pro_lifetime",
      name: t.authorPro.pkgLifetimeName,
      duration_days: 36500,
      price_idr: 499000,
      monthly_equivalent_idr: 0,
      badge: t.authorPro.pkgLifetimeBadge,
      is_lifetime: true,
    },
  ];

  const [status, setStatus] = useState<any>(null);
  const [selectedPackageId, setSelectedPackageId] = useState<string>("pro_3m");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [confirmPurchase, setConfirmPurchase] = useState(false);
  const [qrisModalOpen, setQrisModalOpen] = useState(false);
  const [activeOrder, setActiveOrder] = useState<{
    order_id: string;
    package_name: string;
    total_transfer_idr: number;
    proof_url?: string | null;
    expires_at?: string | null;
    server_time?: string | null;
  } | null>(null);
  const [isUploadingProof, setIsUploadingProof] = useState(false);
  const [proofUploadMessage, setProofUploadMessage] = useState('');
  const creatingOrder = useRef(false);
  const uploadingProof = useRef(false);

  const fetchStatus = async () => {
    const res = await apiGet("author/pro/status", undefined, { forceRefresh: true });
    if (res.success && res.data) setStatus(res.data);
  };

  useEffect(() => {
    fetchStatus();
  }, [locale]);

  const defaultPkgById = new Map(defaultProPackages.map((p) => [p.id, p]));
  const proPackages: ProPackage[] =
    Array.isArray(status?.packages) && status.packages.length > 0
      ? status.packages.map((pkg: ProPackage) => {
          const localized = defaultPkgById.get(pkg.id);
          return localized
            ? { ...pkg, name: localized.name, badge: localized.badge }
            : pkg;
        })
      : defaultProPackages;

  const selectedPackage =
    proPackages.find((p) => p.id === selectedPackageId) ?? proPackages[1] ?? proPackages[0];

  const handleOpenPayment = async () => {
    if (!user) {
      toast.info(t.authorPro.loginFirstToast);
      return;
    }
    if (creatingOrder.current || uploadingProof.current) return;
    creatingOrder.current = true;
    setIsSubmitting(true);
    setQrisModalOpen(false);
    setActiveOrder(null);
    try {
      const res = await apiPost("author/pro/subscribe", {
        package_id: selectedPackage.id,
      });
      const orderId = res.data?.order_id;
      const amount = res.data?.total_transfer_idr;
      if (!res.success || typeof orderId !== "string" || !orderId.trim() ||
          typeof amount !== "number" || !Number.isFinite(amount) || amount <= 0) {
        toast.error(res.success ? t.authorPro.incompleteOrderToast : res.message || t.authorPro.createOrderFailedToast);
        return;
      }
      setActiveOrder({
        order_id: orderId,
        package_name: res.data.package_name || selectedPackage.name,
        total_transfer_idr: amount,
        proof_url: res.data?.proof_url,
        expires_at: res.data?.expires_at,
        server_time: res.data?.server_time,
      });
      setQrisModalOpen(true);
    } catch {
      toast.error(t.authorPro.createOrderFailedToast);
    } finally {
      creatingOrder.current = false;
      setIsSubmitting(false);
    }
  };

  const handleUploadProof = async (file: File): Promise<boolean> => {
    if (uploadingProof.current) return false;
    if (!activeOrder?.order_id) {
      toast.error(t.authorPro.orderNotFoundToast);
      return false;
    }
    uploadingProof.current = true;
    setIsUploadingProof(true);
    setProofUploadMessage('');
    try {
      const form = new FormData();
      form.append("file", file);
      const res = await apiPost(`topup/${encodeURIComponent(activeOrder.order_id)}/proof`, form);
      if (!res.success) {
        setProofUploadMessage(res.message || t.authorPro.proofNotSentToast);
        toast.error(res.message || t.authorPro.uploadProofFailedToast);
        return false;
      }
      toast.success(t.authorPro.proofSentToAdminToast);
      if (isUploadedProofUrl(res.data?.proof_url)) {
        setActiveOrder((order) => order ? { ...order, proof_url: res.data.proof_url } : order);
      }
      // Refresh failures must not turn an accepted proof into a retryable upload.
      await Promise.allSettled([fetchStatus(), refreshProfile()]);
      return true;
    } catch {
      setProofUploadMessage(t.authorPro.proofSendNetworkError);
      toast.error(t.authorPro.uploadProofFailedToast);
      return false;
    } finally {
      uploadingProof.current = false;
      setIsUploadingProof(false);
    }
  };

  const isPro = Boolean(status?.is_author_pro ?? user?.is_author_pro);
  const daysLeft = status?.days_left ?? 0;
  const expiryDate = status?.author_pro_until
    ? formatDate(status.author_pro_until, {
        day: "numeric",
        month: "long",
        year: "numeric",
      })
    : null;

  return (
    <AppShell>
      <div className="max-w-4xl mx-auto space-y-6">
        <section className="pop-card p-4 text-sm" role="status">
          {!status
            ? t.authorPro.loadingSubscriptionStatus
            : isPro
            ? status.is_lifetime
              ? t.authorPro.proActiveForeverStatus
              : expiryDate
              ? t.authorPro.proActiveUntilStatus(expiryDate, daysLeft)
              : tr("Author Pro is active.", "Author Pro aktif.")
            : t.authorPro.freeAuthorStatus}
        </section>
        {status?.pending_order?.order_id && Number(status.pending_order.amount_idr) > 0 && (
          <section className="pop-card flex flex-wrap items-center justify-between gap-3 p-4">
            <div>
              <p className="text-sm font-bold">{t.authorPro.authorProPaymentTitle}</p>
              <p className="text-xs" style={{ color: tokens.textSecondary }}>
                {isUploadedProofUrl(status.pending_order.proof_url) ? t.authorPro.proofSentWaitingStatus : t.authorPro.continueOrSendProofStatus}
              </p>
            </div>
            <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={() => {
              const pending = status.pending_order;
              setActiveOrder({ order_id: String(pending.order_id),
                package_name: pending.package_name || `Author Pro (${pending.duration_days} ${t.authorPro.daysSuffix})`,
                total_transfer_idr: Number(pending.amount_idr), proof_url: pending.proof_url, expires_at: pending.expires_at, server_time: pending.server_time });
              setQrisModalOpen(true);
            }}>{t.authorPro.continuePaymentBtn}</button>
          </section>
        )}
        {/* Top Header Card */}
        <div className="pop-card p-6 sm:p-8 space-y-6">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
            <div className="flex items-center gap-3">
              <div
                style={{
                  backgroundColor: tokens.accent,
                  color: "#ffffff",
                }}
                className="w-12 h-12 rounded-2xl flex items-center justify-center shadow-[3px_3px_0px_rgba(29,22,17,0.28)]"
              >
                <Crown className="w-6 h-6" />
              </div>
              <div>
                <div className="flex items-center gap-2">
                  <h1 className="font-display text-2xl font-black">
                    AltVerse Author Pro
                  </h1>
                  {isPro && (
                    <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold bg-amber-400 text-zinc-950 uppercase">
                      PRO ACTIVE
                    </span>
                  )}
                </div>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  {t.authorPro.subtitle}
                </p>
              </div>
            </div>

            {isPro && (
              <div
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-4 py-2.5 rounded-xl border-[1.5px] text-xs font-bold shrink-0"
              >
                <div className="text-[11px] opacity-75">{t.authorPro.proActivePeriodLabel}</div>
                <div style={{ color: tokens.accent }} className="font-extrabold">
                  {daysLeft > 1000 ? t.authorPro.lifetimeForeverLabel : `${daysLeft} ${t.authorPro.daysLeftSuffix} (${expiryDate})`}
                </div>
              </div>
            )}
          </div>

          {/* Core Highlights Grid */}
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3.5 pt-1">
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-xl border-[1.5px] space-y-1.5"
            >
              <Smartphone style={{ color: tokens.accent }} className="w-5 h-5" />
              <div className="font-display font-extrabold text-sm">
                {t.authorPro.card1Title}
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {t.authorPro.card1Desc}
              </p>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-xl border-[1.5px] space-y-1.5"
            >
              <Coins className="w-5 h-5 text-amber-500" />
              <div className="font-display font-extrabold text-sm">
                {t.authorPro.card2Title}
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {t.authorPro.card2Desc}
              </p>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-xl border-[1.5px] space-y-1.5"
            >
              <Award className="w-5 h-5 text-emerald-500" />
              <div className="font-display font-extrabold text-sm">
                {t.authorPro.card3Title}
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {t.authorPro.card3Desc}
              </p>
            </div>
          </div>
        </div>

        {/* Package Selection Section */}
        <section className="space-y-4">
          <div className="flex items-center justify-between">
            <div>
              <h2 className="font-display text-lg font-extrabold">
                {t.authorPro.choosePlanTitle}
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {t.authorPro.choosePlanSubtitle}
              </p>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            {proPackages.map((pkg) => {
              const isSelected = selectedPackageId === pkg.id;
              return (
                <div
                  key={pkg.id}
                  onClick={() => setSelectedPackageId(pkg.id)}
                  style={{
                    backgroundColor: isSelected ? tokens.surface : tokens.surfaceAlt,
                    borderColor: isSelected ? tokens.accent : tokens.border,
                  }}
                  className={`relative p-5 rounded-2xl border-[2px] transition cursor-pointer flex flex-col justify-between space-y-4 ${
                    isSelected
                      ? "shadow-[4px_4px_0px_rgba(29,22,17,0.3)] scale-[1.02]"
                      : "hover:opacity-90"
                  }`}
                >
                  <div className="space-y-2">
                    <span
                      style={{
                        backgroundColor: isSelected ? tokens.accent : tokens.surface,
                        color: isSelected ? "#ffffff" : tokens.textSecondary,
                        borderColor: tokens.border,
                      }}
                      className="inline-block px-2 py-0.5 rounded-md border text-[9.5px] font-black uppercase tracking-wider"
                    >
                      {pkg.badge}
                    </span>

                    <div className="font-display font-extrabold text-base leading-snug">
                      {pkg.name}
                    </div>

                    <div className="pt-1">
                      <div className="font-display font-black text-2xl text-amber-500">
                        Rp {formatRupiah(pkg.price_idr)}
                      </div>
                      {pkg.monthly_equivalent_idr > 0 ? (
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px] font-semibold"
                        >
                          Rp {formatRupiah(pkg.monthly_equivalent_idr)} {t.authorPro.perMonthSuffix}
                        </div>
                      ) : (
                        <div className="text-[11px] font-bold text-emerald-500">
                          {t.authorPro.lifetimeAccessLabel}
                        </div>
                      )}
                    </div>
                  </div>

                  <div className="pt-2">
                    <div
                      style={{
                        backgroundColor: isSelected ? tokens.accent : tokens.surface,
                        color: isSelected ? "#ffffff" : tokens.textPrimary,
                        borderColor: tokens.border,
                      }}
                      className="w-full py-2 px-3 rounded-xl border text-xs font-bold text-center flex items-center justify-center gap-1.5 transition"
                    >
                      {isSelected ? (
                        <>
                          <Check className="w-4 h-4 stroke-[3]" />
                          <span>{t.authorPro.selectedBtn}</span>
                        </>
                      ) : (
                        <span>{t.authorPro.selectPlanBtn}</span>
                      )}
                    </div>
                  </div>
                </div>
              );
            })}
          </div>

          {/* Upgrade Action CTA */}
          <div className="pop-card p-5 sm:p-6 flex flex-col sm:flex-row items-center justify-between gap-4">
            <div className="space-y-1">
              <div className="font-display font-extrabold text-base">
                {selectedPackage.name}
              </div>
              <div style={{ color: tokens.textSecondary }} className="text-xs">
                {t.authorPro.totalPaymentPrefix}{" "}
                <strong className="text-amber-500 font-extrabold text-sm">
                  Rp {formatRupiah(selectedPackage.price_idr)}
                </strong>{" "}
                {t.authorPro.noHiddenFeesSuffix}
              </div>
            </div>

            <button
              onClick={() => setConfirmPurchase(true)}
              disabled={isSubmitting}
              className="pop-btn-primary w-full sm:w-auto px-7 py-3 text-sm flex items-center justify-center gap-2 cursor-pointer shadow-[3px_3px_0px_rgba(29,22,17,0.35)]"
            >
              <Zap className="w-4 h-4" />
              <span>
                {isSubmitting ? t.authorPro.preparingQris : t.authorPro.payNowViaQrisBtn}
              </span>
              <ArrowRight className="w-4 h-4" />
            </button>
          </div>
        </section>

        {/* Benefits Comparison Table */}
        <div className="pop-card p-6 space-y-4">
          <h3 className="font-display font-extrabold text-base flex items-center gap-2">
            <ShieldCheck style={{ color: tokens.accent }} className="w-5 h-5" />
            <span>{t.authorPro.comparisonTitle}</span>
          </h3>

          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs border-collapse">
              <thead>
                <tr
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="border-b font-extrabold uppercase text-[10.5px]"
                >
                  <th className="p-3">{t.authorPro.colPlatformFeature}</th>
                  <th className="p-3 text-center">{t.authorPro.colFreeAuthor}</th>
                  <th className="p-3 text-center" style={{ color: tokens.accent }}>
                    {t.authorPro.colAuthorPro}
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y" style={{ borderColor: tokens.border }}>
                <tr>
                  <td className="p-3 font-semibold">{t.authorPro.row1Feature}</td>
                  <td className="p-3 text-center text-zinc-500">{t.authorPro.row1Free}</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    {t.authorPro.row1Pro}
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">{t.authorPro.row2Feature}</td>
                  <td className="p-3 text-center text-rose-500">{t.authorPro.row2Free}</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    {t.authorPro.row2Pro}
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">{t.authorPro.row3Feature}</td>
                  <td className="p-3 text-center text-zinc-500">{t.authorPro.row3Free}</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    {t.authorPro.row3Pro}
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">{t.authorPro.row4Feature}</td>
                  <td className="p-3 text-center text-zinc-500">{t.authorPro.row4Free}</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    {t.authorPro.row4Pro}
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">{t.authorPro.row5Feature}</td>
                  <td className="p-3 text-center text-zinc-500">{t.authorPro.row5Free}</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    {t.authorPro.row5Pro}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      {confirmPurchase && selectedPackage && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-sm">
          <div role="dialog" aria-modal="true" aria-labelledby="pro-confirm-title" className="pop-card w-full max-w-sm p-6 space-y-5">
            <div className="space-y-1">
              <h2 id="pro-confirm-title" className="font-display font-extrabold text-base">{t.authorPro.confirmModalTitle}</h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">{t.authorPro.confirmModalSubtitle}</p>
            </div>
            <div className="rounded-xl border p-4 space-y-2 text-xs" style={{ borderColor: tokens.border, backgroundColor: tokens.surfaceAlt }}>
              <div className="flex items-start justify-between gap-3"><span style={{ color: tokens.textSecondary }}>{t.authorPro.packageLabel}</span><strong className="text-right">{selectedPackage.name}</strong></div>
              <div className="flex justify-between gap-3"><span style={{ color: tokens.textSecondary }}>{t.authorPro.accessDurationLabel}</span><strong>{selectedPackage.is_lifetime ? t.authorPro.foreverLabel : `${selectedPackage.duration_days} ${t.authorPro.daysSuffix}`}</strong></div>
              <div className="flex justify-between gap-3 border-t pt-2 text-sm" style={{ borderColor: tokens.border }}><strong>{t.authorPro.totalPaymentLabel}</strong><strong className="text-amber-500">Rp {formatRupiah(selectedPackage.price_idr)}</strong></div>
            </div>
            <div className="flex gap-3">
              <button type="button" onClick={() => setConfirmPurchase(false)} disabled={isSubmitting} className="pop-btn-outline flex-1 py-2.5 text-xs">{t.authorPro.cancelBtn}</button>
              <button type="button" onClick={async () => { setConfirmPurchase(false); await handleOpenPayment(); }} disabled={isSubmitting} className="pop-btn-primary flex-1 py-2.5 text-xs font-bold">
                {isSubmitting ? t.authorPro.processing : t.authorPro.continueToQrisBtn}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Dynamic QRIS Modal */}
      <QrisPaymentModal
        key={activeOrder?.order_id ?? "no-order"}
        isOpen={qrisModalOpen && Boolean(activeOrder)}
        onClose={() => { if (!uploadingProof.current) setQrisModalOpen(false); }}
        title={t.authorPro.qrisModalTitle}
        packageName={activeOrder?.package_name ?? selectedPackage.name}
        amountIdr={activeOrder?.total_transfer_idr ?? 0}
        userName={user?.display_name || user?.name || user?.username || "Author"}
        orderId={activeOrder?.order_id}
        expiresAt={activeOrder?.expires_at}
        serverTime={activeOrder?.server_time}
        initialProofUrl={activeOrder?.proof_url}
        onUploadProof={handleUploadProof}
        isUploadingProof={isUploadingProof}
        proofUploadMessage={proofUploadMessage}
      />
    </AppShell>
  );
}
