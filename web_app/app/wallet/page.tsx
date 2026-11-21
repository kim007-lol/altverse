'use client';

import React, { useEffect, useRef, useState } from 'react';
import {
  Wallet as WalletIcon,
  Coins,
  Sparkles,
  PlusCircle,
  History,
  CheckCircle2,
  Award,
} from 'lucide-react';
import { toast } from 'sonner';
import { AppShell } from '@/components/layout/app-shell';
import { QrisPaymentModal } from '@/components/shared/qris-payment-modal';
import { apiGet, apiPost, getCached } from '@/lib/api-client';
import { useAuthStore } from '@/lib/auth-store';
import { useThemeStore } from '@/lib/theme-store';
import { isUploadedProofUrl } from '@/lib/qris-helper';

export default function WalletPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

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
    if (!user) return;
    let mounted = true;
    setWalletLoading(true);
    Promise.all([
      apiGet('wallet'),
      apiGet('reader/topup/packages'),
      apiGet('wallet/tier-progress'),
      apiGet('reader/topup/history'),
    ]).then(([wRes, pRes, tRes, hRes]) => {
      if (!mounted) return;
      if (wRes.success && wRes.data) setWallet(wRes.data);
      setWalletError(wRes.success ? '' : wRes.message || 'Riwayat koin belum dapat dimuat. Coba muat ulang.');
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
  }, [user]);

  const handleCreateTopup = async (pkg: any) => {
    if (!user) {
      toast.info('Silakan login untuk melakukan Top-Up Koin');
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
            ? 'Data order pembayaran tidak lengkap. Coba lagi.'
            : res.message || 'Gagal membuat order pembayaran',
        );
        return;
      }
      setQrisModalData({
        packageName: pkg.name || `${pkg.coins} Koin Altverse`,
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
      toast.error('Gagal menyiapkan pembayaran. Coba lagi.');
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
      toast.error(
        'Order pembayaran tidak ditemukan. Buat order terlebih dahulu.',
      );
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
        setProofUploadMessage(res.message || 'Bukti belum terkirim. Coba lagi.');
        toast.error(res.message || 'Gagal mengunggah bukti pembayaran');
        return false;
      }
      toast.success('Bukti pembayaran berhasil diunggah!');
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
      setProofUploadMessage('Bukti gagal dikirim. Periksa koneksi lalu coba lagi.');
      toast.error('Gagal mengunggah bukti pembayaran. Coba lagi.');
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
            <span>Dompet Koin & Top-Up</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Kelola saldo koin, pantau Tier Reader/Author, dan lihat riwayat
            transaksi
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
                Saldo Aktif
              </div>
              <div className="font-display text-3xl font-black flex items-center gap-2">
                <Coins className="w-7 h-7 text-amber-400" />
                <span>{Number(coins).toLocaleString('id-ID')} Koin</span>
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-xs pt-1"
              >
                Lifetime XP:{' '}
                <strong style={{ color: tokens.accent }}>
                  {Number(
                    user?.exp_points ?? user?.lifetime_xp ?? user?.xp ?? 0,
                  ).toLocaleString('id-ID')}{' '}
                  XP
                </strong>
              </div>
            </div>
          </div>

          <div className="pop-card p-6 space-y-2">
            <div className="flex items-center justify-between text-xs font-bold">
              <span className="flex items-center gap-1.5">
                <Award style={{ color: tokens.accent }} className="w-4 h-4" />
                <span>
                  Tier Saat Ini:{' '}
                  <strong className="uppercase">
                    {tierProgress?.current_tier ||
                      user?.author_tier ||
                      'Bronze'}
                  </strong>
                </span>
              </span>
              {tierProgress?.next_tier && (
                <span style={{ color: tokens.textSecondary }}>
                  Menuju {tierProgress.next_tier}
                </span>
              )}
            </div>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Tingkatkan aktivitas baca, misi, dan publikasi karya untuk membuka
              benefit eksklusif tiap tier.
            </p>
          </div>
        </div>

        {/* Top-Up Packages */}
        <section className="space-y-3">
          <h2 className="font-display text-lg font-extrabold flex items-center gap-2">
            <PlusCircle style={{ color: tokens.accent }} className="w-5 h-5" />
            <span>Pilih Paket Top-Up Koin</span>
          </h2>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            {packages.map((pkg: any, idx: number) => (
              <div
                key={pkg.id ?? idx}
                className="pop-card p-5 flex flex-col justify-between space-y-4"
              >
                <div className="space-y-1">
                  <div className="text-xs font-bold opacity-75">
                    {pkg.name || `Paket #${idx + 1}`}
                  </div>
                  <div className="font-display text-2xl font-black text-amber-400 flex items-center gap-1.5">
                    <Coins className="w-5 h-5" />
                    <span>
                      {Number(pkg.coins ?? 0).toLocaleString('id-ID')} Koin
                    </span>
                  </div>
                  {Number(pkg.bonus ?? pkg.bonus_coins ?? 0) > 0 && (
                    <div className="text-[11px] font-bold text-emerald-400">
                      + Bonus {Number(pkg.bonus ?? pkg.bonus_coins ?? 0)} Koin
                    </div>
                  )}
                </div>

                <button
                  onClick={() => setConfirmPackage(pkg)}
                  disabled={isCreatingOrder}
                  className="pop-btn-primary w-full py-2.5 text-xs cursor-pointer"
                >
                  Rp{' '}
                  {Number(pkg.price_idr ?? pkg.price ?? 0).toLocaleString(
                    'id-ID',
                  )}
                </button>
              </div>
            ))}
          </div>
        </section>

        {/* Top-Up Orders & Proof Upload */}
        {topupHistory.length > 0 && (
          <section className="pop-card p-5 space-y-3">
            <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
              <Sparkles style={{ color: tokens.accent }} className="w-4 h-4" />
              <span>Status Order Top-Up</span>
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
                        Order #{orderId} -{' '}
                        {ord.coins ?? ord.coins_requested ?? 0} Koin
                      </div>
                      <div style={{ color: tokens.textSecondary }}>
                        Status: <strong className="uppercase">{status}</strong>
                        {isUploadedProofUrl(ord.proof_url) ? ' • Bukti terkirim' : ''}
                      </div>
                    </div>

                    {status === 'pending' ? (
                      <div className="flex flex-wrap items-center gap-2">
                        <button
                          type="button"
                          onClick={() =>
                            setQrisModalData({
                              packageName: `${ord.coins ?? ord.coins_requested ?? 0} Koin Altverse`,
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
                          <span>Bayar / Upload Bukti</span>
                        </button>
                      </div>
                    ) : (
                      <span className="inline-flex items-center gap-1 text-emerald-400 font-bold">
                        <CheckCircle2 className="w-4 h-4" />
                        <span>Selesai</span>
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
            <span>Riwayat Mutasi Koin</span>
          </h2>
          {walletLoading ? <p role="status" className="py-6 text-center text-xs">Memuat mutasi koin...</p> : walletError ? <p role="alert" className="py-6 text-center text-xs">{walletError}</p> : transactions.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="py-6 text-center text-xs"
            >
              Belum ada mutasi transaksi koin.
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
                        {tx.description || tx.type || 'Transaksi Koin'}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px]"
                      >
                        {tx.created_at
                          ? new Date(tx.created_at).toLocaleString('id-ID')
                          : ''}
                      </div>
                    </div>
                    <span
                      className={`font-extrabold ${
                        amt >= 0 ? 'text-emerald-400' : 'text-rose-400'
                      }`}
                    >
                      {amt >= 0 ? `+${amt}` : amt} Koin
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
                Konfirmasi Pembelian Koin
              </h3>
              <p className="text-xs text-zinc-400">
                Pastikan pilihan paket koin Altverse sudah sesuai sebelum
                melanjutkan.
              </p>
            </div>

            <div className="p-4 rounded-xl bg-zinc-900/80 border border-zinc-800 space-y-2 text-xs">
              <div className="flex justify-between">
                <span className="text-zinc-400">Paket</span>
                <span className="font-bold text-zinc-200">
                  {confirmPackage.name || `${confirmPackage.coins} Koin`}
                </span>
              </div>
              <div className="flex justify-between">
                <span className="text-zinc-400">Koin Didapat</span>
                <span className="font-extrabold text-amber-400">
                  {confirmPackage.coins} Koin
                  {Number(
                    confirmPackage.bonus_coins ?? confirmPackage.bonus ?? 0,
                  ) > 0 &&
                    ` (+${Number(confirmPackage.bonus_coins ?? confirmPackage.bonus ?? 0)} Bonus)`}
                </span>
              </div>
              <div className="flex justify-between border-t border-zinc-800 pt-2 text-sm">
                <span className="font-bold text-zinc-300">Total Harga</span>
                <span className="font-black" style={{ color: tokens.accent }}>
                  Rp{' '}
                  {Number(
                    confirmPackage.price_idr ?? confirmPackage.price ?? 0,
                  ).toLocaleString('id-ID')}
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
                Batal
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
                {isCreatingOrder ? 'Memproses...' : 'Lanjut Bayar QRIS'}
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
          title="Top-Up Koin QRIS"
          packageName={qrisModalData.packageName}
          amountIdr={qrisModalData.amountIdr}
          orderId={qrisModalData.orderId}
          initialProofUrl={qrisModalData.proofUrl}
          expiresAt={qrisModalData.expiresAt}
          serverTime={qrisModalData.serverTime}
          userName={
            user?.display_name || user?.name || user?.username || 'Reader'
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
