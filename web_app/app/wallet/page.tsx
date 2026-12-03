'use client';

import React, { useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import {
  Wallet as WalletIcon,
  Coins,
  Sparkles,
  PlusCircle,
  History,
  CheckCircle2,
  Award,
  Crown,
  ArrowRight,
} from 'lucide-react';
import { toast } from 'sonner';
import { AppShell } from '@/components/layout/app-shell';
import { QrisPaymentModal } from '@/components/shared/qris-payment-modal';
import { apiGet, apiPost, getCached } from '@/lib/api-client';
import { useAuthStore } from '@/lib/auth-store';
import {
  formatAuthorTierLabel,
  formatTierBenefitLabel,
  formatTierReqLabel,
  getAuthorTierStyle,
} from '@/lib/badge-tier-visuals';
import { translateServerMessage } from '@/lib/i18n';
import { useThemeStore } from '@/lib/theme-store';
import { isUploadedProofUrl } from '@/lib/qris-helper';
import { useTranslation } from '@/lib/use-translation';

export default function WalletPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, locale, formatNumber, formatCurrencyIDR, formatDateTime } = useTranslation();

  const cachedWallet = getCached('wallet');
  const cachedPackages = getCached('reader/topup/packages');
  const cachedTier = getCached('wallet/tier-progress');

  const [wallet, setWallet] = useState<any>(() => cachedWallet?.data ?? null);
  const [walletLoading, setWalletLoading] = useState(!cachedWallet?.success);
  const [walletError, setWalletError] = useState('');
  const [packages, setPackages] = useState<any[]>(() => {
    const d = cachedPackages?.data;
    if (Array.isArray(d)) return d;
    if (Array.isArray(d?.data)) return d.data;
    if (Array.isArray(d?.packages)) return d.packages;
    return [
      { id: 'pkg_100', name: 'Starter Pack', coins: 100, price_idr: 15000, bonus: 0 },
      { id: 'pkg_300', name: 'Popular Pack', coins: 300, price_idr: 42000, bonus: 30 },
      { id: 'pkg_500', name: 'Value Pack', coins: 500, price_idr: 65000, bonus: 75 },
      { id: 'pkg_1000', name: 'Mega Pack', coins: 1000, price_idr: 120000, bonus: 200 },
      { id: 'pkg_2500', name: 'Sultan Pack', coins: 2500, price_idr: 275000, bonus: 600 },
    ];
  });
  const [tierProgress, setTierProgress] = useState<any>(
    () => cachedTier?.data ?? null,
  );
  const [topupHistory, setTopupHistory] = useState<any[]>([]);
  const [isCreatingOrder, setIsCreatingOrder] = useState(false);
  const [isUploadingProof, setIsUploadingProof] = useState(false);
  const [proofUploadMessage, setProofUploadMessage] = useState('');
  const creatingOrder = useRef(false);
  const uploadingProof = useRef(false);
  const [confirmPackage, setConfirmPackage] = useState<any | null>(null);
  const [qrisModalData, setQrisModalData] = useState<{
    packageName: string;
    amountIdr: number;
    orderId: string;
    proofUrl?: string | null;
    expiresAt?: string | null;
    serverTime?: string | null;
  } | null>(null);

  useEffect(() => {
    if (!user) {
      setWallet(null);
      setTierProgress(null);
      setTopupHistory([]);
      setWalletLoading(false);
      return;
    }
    let mounted = true;
    setWalletLoading(true);
    Promise.all([
      apiGet('wallet', undefined, { forceRefresh: true }),
      apiGet('reader/topup/packages', undefined, { forceRefresh: true }),
      apiGet('wallet/tier-progress', undefined, { forceRefresh: true }),
      apiGet('reader/topup/history', undefined, { forceRefresh: true }),
    ]).then(([wRes, pRes, tRes, hRes]) => {
      if (!mounted) return;
      if (wRes.success && wRes.data) setWallet(wRes.data);
      setWalletError(wRes.success ? '' : wRes.message || t.wallet.loadMutationsError);
      setWalletLoading(false);
      if (pRes.success && pRes.data) {
        const list = Array.isArray(pRes.data)
          ? pRes.data
          : Array.isArray(pRes.data.data)
            ? pRes.data.data
            : Array.isArray(pRes.data.packages)
              ? pRes.data.packages
              : [];
        if (list.length > 0) setPackages(list);
      }
      if (tRes.success && tRes.data) setTierProgress(tRes.data);
      if (hRes.success && hRes.data) {
        setTopupHistory(
          Array.isArray(hRes.data)
            ? hRes.data
            : Array.isArray(hRes.data.orders)
              ? hRes.data.orders
              : [],
        );
      }
    });
    return () => {
      mounted = false;
    };
  }, [user, locale]);

  const handleCreateTopup = async (pkg: any) => {
    if (!user) {
      toast.info(t.wallet.loginToTopupToast);
      return;
    }
    if (creatingOrder.current || uploadingProof.current) return;
    creatingOrder.current = true;
    setIsCreatingOrder(true);
    setQrisModalData(null);
    try {
      const res = await apiPost('reader/topup/create', {
        package_id: pkg.id ?? pkg.code,
        payment_method: 'manual_qris',
      });
      const orderId = res.data?.order_id;
      const amount = res.data?.amount_idr;
      if (
        !res.success ||
        typeof orderId !== 'string' ||
        !orderId.trim() ||
        typeof amount !== 'number' ||
        !Number.isFinite(amount) ||
        amount <= 0
      ) {
        toast.error(
          res.success
            ? t.wallet.incompleteOrderToast
            : res.message || t.wallet.createOrderFailedToast,
        );
        return;
      }
      setQrisModalData({
        packageName: pkg.name || `${pkg.coins} ${t.common.coins} AltVerse`,
        amountIdr: amount,
        orderId,
        expiresAt: res.data?.expires_at,
        serverTime: res.data?.server_time,
      });

      // Refresh failures do not invalidate an order already accepted by the server.
      await Promise.allSettled([
        apiGet('reader/topup/history', undefined, { forceRefresh: true }).then(
          (hRes) => {
            if (hRes.success) {
              setTopupHistory(
                Array.isArray(hRes.data)
                  ? hRes.data
                  : Array.isArray(hRes.data?.orders)
                    ? hRes.data.orders
                    : [],
              );
            }
          },
        ),
        refreshProfile(),
      ]);
    } catch {
      setQrisModalData(null);
      toast.error(t.wallet.preparePaymentFailedToast);
    } finally {
      creatingOrder.current = false;
      setIsCreatingOrder(false);
    }
  };

  const handleUploadProof = async (
    orderId: string,
    file?: File,
  ): Promise<boolean> => {
    if (!file || uploadingProof.current) return false;
    if (!orderId?.trim() || orderId === 'undefined') {
      toast.error(t.wallet.orderNotFoundToast);
      return false;
    }
    uploadingProof.current = true;
    setIsUploadingProof(true);
    setProofUploadMessage('');
    try {
      const form = new FormData();
      form.append('file', file);
      const res = await apiPost(
        `topup/${encodeURIComponent(orderId)}/proof`,
        form,
      );
      if (!res.success) {
        setProofUploadMessage(res.message || t.wallet.proofNotSentToast);
        toast.error(res.message || t.wallet.uploadProofFailedToast);
        return false;
      }
      toast.success(t.wallet.proofUploadedToast);
      // A history refresh failure does not invalidate an accepted proof.
      await Promise.allSettled([
        apiGet('reader/topup/history', undefined, { forceRefresh: true }).then(
          (hRes) => {
            if (hRes.success) {
              setTopupHistory(
                Array.isArray(hRes.data)
                  ? hRes.data
                  : Array.isArray(hRes.data?.orders)
                    ? hRes.data.orders
                    : [],
              );
            }
          },
        ),
        refreshProfile(),
      ]);
      return true;
    } catch {
      setProofUploadMessage(t.wallet.proofSendNetworkError);
      toast.error(
        tr(
          'Failed to upload payment proof. Please try again.',
          'Gagal mengunggah bukti pembayaran. Coba lagi.',
        ),
      );
      return false;
    } finally {
      uploadingProof.current = false;
      setIsUploadingProof(false);
    }
  };

  const coins =
    wallet?.coin_balance ??
    wallet?.coins ??
    user?.coins ??
    user?.coin_balance ??
    0;
  const transactions: any[] = Array.isArray(wallet?.transactions)
    ? wallet.transactions
    : [];

  return (
    <AppShell>
      <div className="space-y-6">
        <div>
          <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
            <WalletIcon style={{ color: tokens.accent }} className="w-6 h-6" />
            <span>{t.wallet.title}</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {t.wallet.subtitle}
          </p>
        </div>

        {/* Balance & Tier Overview */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div className="pop-card p-6 flex items-center justify-between">
            <div className="space-y-1">
              <div
                style={{ color: tokens.textSecondary }}
                className="text-xs font-bold uppercase"
              >
                {t.wallet.activeBalance}
              </div>
              <div className="font-display text-3xl font-black flex items-center gap-2">
                <Coins className="w-7 h-7 text-amber-400" />
                <span>
                  {formatNumber(coins)} {t.common.coins}
                </span>
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-xs pt-1"
              >
                {t.wallet.lifetimeXp}{' '}
                <strong style={{ color: tokens.accent }}>
                  {formatNumber(
                    user?.exp_points ?? user?.lifetime_xp ?? user?.xp ?? 0,
                  )}{' '}
                  {t.common.xp}
                </strong>
              </div>
            </div>
          </div>

          {(() => {
            const currentTier = tierProgress?.current_tier || user?.author_tier || 'bronze';
            const nextTier = tierProgress?.next_tier || '';
            const tierStyle = getAuthorTierStyle(currentTier);
            const benefits: string[] = Array.isArray(tierProgress?.current_benefits)
              ? tierProgress.current_benefits
              : [];
            const nextReqs: Record<string, any> =
              nextTier && tierProgress?.progress?.[nextTier]?.requirements
                ? tierProgress.progress[nextTier].requirements
                : {};
            const reqEntries = Object.entries(nextReqs);

            return (
              <div className="pop-card p-6 space-y-3">
                <div className="flex flex-wrap items-center justify-between gap-2 text-xs font-bold">
                  <span className="inline-flex items-center gap-2">
                    <span
                      style={{
                        backgroundColor: tierStyle.badgeBg,
                        borderColor: tierStyle.badgeBorder,
                        color: tierStyle.badgeText,
                      }}
                      className="px-2.5 py-1 rounded-full border text-[11px] font-extrabold uppercase tracking-wider inline-flex items-center gap-1"
                    >
                      <Award style={{ color: tierStyle.iconColor }} className="w-3.5 h-3.5" />
                      <span>{formatAuthorTierLabel(currentTier, tr)}</span>
                    </span>
                  </span>
                  {nextTier && (
                    <span style={{ color: tokens.textSecondary }} className="text-[11px]">
                      {t.wallet.nextTierPrefix}{' '}
                      <strong className="uppercase">{formatAuthorTierLabel(nextTier, tr)}</strong>
                    </span>
                  )}
                </div>

                {benefits.length > 0 ? (
                  <div className="flex flex-wrap gap-1.5">
                    {benefits.map((b) => (
                      <span
                        key={b}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-2 py-0.5 rounded-lg border text-[10px] font-bold"
                      >
                        {formatTierBenefitLabel(b, tr)}
                      </span>
                    ))}
                  </div>
                ) : (
                  <p style={{ color: tokens.textSecondary }} className="text-xs">
                    {t.wallet.tierDesc}
                  </p>
                )}

                {reqEntries.length > 0 && (
                  <div className="space-y-2 pt-1">
                    {reqEntries.map(([key, val]: [string, any]) => {
                      const cur = Number(val?.current ?? 0);
                      const req = Math.max(1, Number(val?.required ?? 1));
                      const pct = Math.min(100, Math.round((cur / req) * 100));
                      return (
                        <div key={key} className="space-y-1">
                          <div className="flex items-center justify-between text-[11px] font-semibold">
                            <span style={{ color: tokens.textSecondary }}>
                              {formatTierReqLabel(key, tr)}
                            </span>
                            <span>
                              {formatNumber(cur)} / {formatNumber(req)}
                            </span>
                          </div>
                          <div
                            style={{ backgroundColor: tokens.surfaceAlt }}
                            className="w-full h-1.5 rounded-full overflow-hidden"
                          >
                            <div
                              style={{
                                width: `${pct}%`,
                                backgroundColor: val?.met ? '#10b981' : tokens.accent,
                              }}
                              className="h-full rounded-full transition-all"
                            />
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>
            );
          })()}
        </div>

        {/* Top-Up Packages */}
        <section className="space-y-3">
          <h2 className="font-display text-lg font-extrabold flex items-center gap-2">
            <PlusCircle style={{ color: tokens.accent }} className="w-5 h-5" />
            <span>{t.wallet.chooseTopupPackage}</span>
          </h2>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            {packages.map((pkg: any, idx: number) => (
              <div
                key={pkg.id ?? idx}
                className="pop-card p-5 flex flex-col justify-between space-y-4"
              >
                <div className="space-y-1">
                  <div className="text-xs font-bold opacity-75">
                    {pkg.name || `${t.wallet.packagePrefix}${idx + 1}`}
                  </div>
                  <div className="font-display text-2xl font-black text-amber-400 flex items-center gap-1.5">
                    <Coins className="w-5 h-5" />
                    <span>
                      {formatNumber(pkg.coins ?? 0)} {t.common.coins}
                    </span>
                  </div>
                  {Number(pkg.bonus ?? pkg.bonus_coins ?? 0) > 0 && (
                    <div className="text-[11px] font-bold text-emerald-400">
                      {t.wallet.bonusPrefix}{' '}
                      {formatNumber(pkg.bonus ?? pkg.bonus_coins ?? 0)}{' '}
                      {t.common.coins}
                    </div>
                  )}
                </div>

                <button
                  onClick={() => setConfirmPackage(pkg)}
                  disabled={isCreatingOrder}
                  className="pop-btn-primary w-full py-2.5 text-xs cursor-pointer"
                >
                  {formatCurrencyIDR(pkg.price_idr ?? pkg.price ?? 0)}
                </button>
              </div>
            ))}
          </div>
        </section>

        {/* Author Pro Upgrade Card (discoverable from both Reader and Author modes) */}
        <section className="pop-card p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div className="flex items-start gap-3.5">
            <div
              style={{ backgroundColor: tokens.accent }}
              className="w-10 h-10 rounded-xl flex items-center justify-center text-white shrink-0 shadow-[2px_2px_0px_rgba(29,22,17,0.28)]"
            >
              <Crown className="w-5 h-5" />
            </div>
            <div className="space-y-1">
              <div className="flex flex-wrap items-center gap-2">
                <h2 className="font-display text-base font-extrabold">
                  {tr('AltVerse Author Pro', 'AltVerse Author Pro')}
                </h2>
                {user?.is_author_pro && (
                  <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-amber-400 text-zinc-950 uppercase">
                    {tr('PRO ACTIVE', 'PRO AKTIF')}
                  </span>
                )}
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {tr(
                  'Unlock unlimited Modern Studio scenes (Free limit: 15), custom call audio, extended analytics, and Author profile banner.',
                  'Buka adegan Modern Studio tanpa batas (batas Free: 15), audio panggilan kustom, analitik lengkap, dan banner profil Author.',
                )}
              </p>
            </div>
          </div>
          <Link
            href="/author/pro"
            className="pop-btn-primary px-4 py-2.5 text-xs inline-flex items-center justify-center gap-1.5 shrink-0"
          >
            <Sparkles className="w-3.5 h-3.5" />
            <span>
              {user?.is_author_pro
                ? tr('Manage Author Pro', 'Kelola Author Pro')
                : tr('View Author Pro Plans', 'Lihat Paket Author Pro')}
            </span>
            <ArrowRight className="w-3.5 h-3.5" />
          </Link>
        </section>

        {/* Top-Up Orders & Proof Upload */}
        {topupHistory.length > 0 && (
          <section className="pop-card p-5 space-y-3">
            <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
              <Sparkles style={{ color: tokens.accent }} className="w-4 h-4" />
              <span>{t.wallet.topupOrderStatus}</span>
            </h2>
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {topupHistory.map((ord: any, idx: number) => {
                const orderId = ord.order_id || ord.id;
                const status = String(ord.status || 'pending').toLowerCase();
                return (
                  <div
                    key={orderId ?? idx}
                    className="py-3 flex flex-wrap items-center justify-between gap-3 text-xs"
                  >
                    <div>
                      <div className="font-extrabold">
                        {t.wallet.orderPrefix}
                        {orderId} -{' '}
                        {formatNumber(ord.coins ?? ord.coins_requested ?? 0)}{' '}
                        {t.common.coins}
                      </div>
                      <div style={{ color: tokens.textSecondary }}>
                        {t.wallet.statusLabel}{' '}
                        <strong className="uppercase">
                          {status === 'pending'
                            ? tr('Pending', 'Menunggu')
                            : status === 'success' || status === 'settlement' || status === 'paid'
                              ? tr('Completed', 'Selesai')
                              : status === 'failed' || status === 'rejected'
                                ? tr('Rejected', 'Ditolak')
                                : status === 'expired'
                                  ? tr('Expired', 'Kedaluwarsa')
                                  : status === 'cancelled' || status === 'cancel'
                                    ? tr('Cancelled', 'Dibatalkan')
                                    : status}
                        </strong>
                        {isUploadedProofUrl(ord.proof_url)
                          ? t.wallet.proofSentSuffix
                          : ''}
                      </div>
                    </div>

                    {status === 'pending' ? (
                      <div className="flex flex-wrap items-center gap-2">
                        <button
                          type="button"
                          onClick={() =>
                            setQrisModalData({
                              packageName: `${ord.coins ?? ord.coins_requested ?? 0} ${t.common.coins} AltVerse`,
                              amountIdr: Number(ord.amount_idr ?? 0),
                              orderId: String(orderId),
                              proofUrl: isUploadedProofUrl(ord.proof_url) ? ord.proof_url : null,
                              expiresAt: ord.expires_at,
                              serverTime: ord.server_time,
                            })
                          }
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="px-3 py-1.5 rounded-xl border font-bold inline-flex items-center gap-1.5 cursor-pointer hover:opacity-80"
                        >
                          <span>{t.wallet.payOrUploadProof}</span>
                        </button>
                      </div>
                    ) : (
                      <span className="inline-flex items-center gap-1 text-emerald-400 font-bold">
                        <CheckCircle2 className="w-4 h-4" />
                        <span>{t.wallet.completed}</span>
                      </span>
                    )}
                  </div>
                );
              })}
            </div>
          </section>
        )}

        {/* Wallet Mutations History */}
        <section className="pop-card p-5 space-y-3">
          <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
            <History style={{ color: tokens.accent }} className="w-4 h-4" />
            <span>{t.wallet.coinMutationHistory}</span>
          </h2>
          {walletLoading ? <p role="status" className="py-6 text-center text-xs">{t.wallet.loadingMutations}</p> : walletError ? <p role="alert" className="py-6 text-center text-xs">{walletError}</p> : transactions.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="py-6 text-center text-xs"
            >
              {t.wallet.emptyMutations}
            </div>
          ) : (
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {transactions.map((tx: any, idx: number) => {
                const amt = Number(tx.coins ?? tx.amount ?? 0);
                return (
                  <div
                    key={tx.id ?? idx}
                    className="py-3 flex items-center justify-between text-xs"
                  >
                    <div>
                      <div className="font-bold">
                        {translateServerMessage(tx.description, locale) ||
                          (tx.type === 'purchase'
                            ? tr('Coin Purchase / Support', 'Pembelian / Dukungan Koin')
                            : tx.type === 'topup'
                              ? tr('Coin Top-Up', 'Top-Up Koin')
                              : tx.type === 'reward'
                                ? tr('Reward Credit', 'Hadiah Koin')
                                : tx.type === 'withdrawal'
                                  ? tr('Withdrawal', 'Penarikan Dana')
                                  : tx.type === 'royalty'
                                    ? tr('Creator Royalty', 'Royalti Kreator')
                                    : tx.type) ||
                          t.wallet.defaultTxTitle}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px]"
                      >
                        {tx.created_at ? formatDateTime(tx.created_at) : ''}
                      </div>
                    </div>
                    <span
                      className={`font-extrabold ${
                        amt >= 0 ? 'text-emerald-400' : 'text-rose-400'
                      }`}
                    >
                      {amt >= 0 ? `+${formatNumber(amt)}` : formatNumber(amt)}{' '}
                      {t.common.coins}
                    </span>
                  </div>
                );
              })}
            </div>
          )}
        </section>
      </div>

      {confirmPackage && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-sm">
          <div role="dialog" aria-modal="true" aria-labelledby="topup-confirm-title" className="pop-card w-full max-w-sm p-6 space-y-5 bg-zinc-950 border border-zinc-800 shadow-2xl rounded-2xl">
            <div className="space-y-1">
              <h3 id="topup-confirm-title" className="font-display font-extrabold text-base text-zinc-100">
                {t.wallet.confirmPurchaseTitle}
              </h3>
              <p className="text-xs text-zinc-400">
                {t.wallet.confirmPurchaseSubtitle}
              </p>
            </div>

            <div className="p-4 rounded-xl bg-zinc-900/80 border border-zinc-800 space-y-2 text-xs">
              <div className="flex justify-between">
                <span className="text-zinc-400">{t.wallet.packageLabel}</span>
                <span className="font-bold text-zinc-200">
                  {confirmPackage.name ||
                    `${formatNumber(confirmPackage.coins)} ${t.common.coins}`}
                </span>
              </div>
              <div className="flex justify-between">
                <span className="text-zinc-400">{t.wallet.coinsReceivedLabel}</span>
                <span className="font-extrabold text-amber-400">
                  {formatNumber(confirmPackage.coins)} {t.common.coins}
                  {Number(
                    confirmPackage.bonus_coins ?? confirmPackage.bonus ?? 0,
                  ) > 0 &&
                    ` (+${formatNumber(confirmPackage.bonus_coins ?? confirmPackage.bonus ?? 0)} ${t.wallet.bonusSuffix})`}
                </span>
              </div>
              <div className="flex justify-between border-t border-zinc-800 pt-2 text-sm">
                <span className="font-bold text-zinc-300">{t.wallet.totalPriceLabel}</span>
                <span className="font-black" style={{ color: tokens.accent }}>
                  {formatCurrencyIDR(
                    confirmPackage.price_idr ?? confirmPackage.price ?? 0,
                  )}
                </span>
              </div>
            </div>

            <div className="flex gap-3 pt-2">
              <button
                type="button"
                onClick={() => setConfirmPackage(null)}
                disabled={isCreatingOrder}
                className="pop-btn-outline flex-1 py-2.5 text-xs cursor-pointer text-zinc-300 hover:text-white"
              >
                {t.wallet.cancel}
              </button>
              <button
                type="button"
                onClick={async () => {
                  const targetPkg = confirmPackage;
                  setConfirmPackage(null);
                  await handleCreateTopup(targetPkg);
                }}
                disabled={isCreatingOrder}
                className="pop-btn-primary flex-1 py-2.5 text-xs font-bold cursor-pointer"
              >
                {isCreatingOrder ? t.wallet.processing : t.wallet.continueToQris}
              </button>
            </div>
          </div>
        </div>
      )}

      {qrisModalData && (
        <QrisPaymentModal
          isOpen={Boolean(qrisModalData)}
          onClose={() => {
            if (!uploadingProof.current) setQrisModalData(null);
          }}
          title={t.wallet.qrisModalTitle}
          packageName={qrisModalData.packageName}
          amountIdr={qrisModalData.amountIdr}
          orderId={qrisModalData.orderId}
          initialProofUrl={qrisModalData.proofUrl}
          expiresAt={qrisModalData.expiresAt}
          serverTime={qrisModalData.serverTime}
          userName={
            user?.display_name || user?.name || user?.username || tr('Reader', 'Pembaca')
          }
          onUploadProof={(file) =>
            handleUploadProof(qrisModalData.orderId, file)
          }
          isUploadingProof={isUploadingProof}
          proofUploadMessage={proofUploadMessage}
        />
      )}
    </AppShell>
  );
}
