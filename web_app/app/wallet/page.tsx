"use client";

import React, { useEffect, useState } from "react";
import {
  Wallet as WalletIcon,
  Coins,
  Sparkles,
  PlusCircle,
  Upload,
  History,
  CheckCircle2,
  Award,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost, getCached } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function WalletPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const cachedWallet = getCached("wallet");
  const cachedPackages = getCached("reader/topup/packages");
  const cachedTier = getCached("wallet/tier-progress");

  const [wallet, setWallet] = useState<any>(() => cachedWallet?.data ?? null);
  const [packages, setPackages] = useState<any[]>(() =>
    Array.isArray(cachedPackages?.data)
      ? cachedPackages.data
      : Array.isArray(cachedPackages?.data?.packages)
      ? cachedPackages.data.packages
      : [
          { id: "pkg_50", name: "Paket Starter", coins: 50, price_idr: 10000 },
          { id: "pkg_150", name: "Paket Pembaca", coins: 150, price_idr: 25000 },
          { id: "pkg_350", name: "Paket Sultan AU", coins: 350, price_idr: 50000 },
          { id: "pkg_1000", name: "Paket Mega Koin", coins: 1000, price_idr: 125000 },
        ]
  );
  const [tierProgress, setTierProgress] = useState<any>(
    () => cachedTier?.data ?? null
  );
  const [topupHistory, setTopupHistory] = useState<any[]>([]);
  const [isCreatingOrder, setIsCreatingOrder] = useState(false);

  useEffect(() => {
    if (!user) return;
    let mounted = true;
    Promise.all([
      apiGet("wallet"),
      apiGet("reader/topup/packages"),
      apiGet("wallet/tier-progress"),
      apiGet("reader/topup/history"),
    ]).then(([wRes, pRes, tRes, hRes]) => {
      if (!mounted) return;
      if (wRes.success && wRes.data) setWallet(wRes.data);
      if (pRes.success && pRes.data) {
        const list = Array.isArray(pRes.data)
          ? pRes.data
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
            : []
        );
      }
    });
    return () => {
      mounted = false;
    };
  }, [user]);

  const handleCreateTopup = async (pkg: any) => {
    if (!user) {
      toast.info("Silakan login untuk melakukan Top-Up Koin");
      return;
    }
    setIsCreatingOrder(true);
    try {
      const res = await apiPost("reader/topup/create", {
        package_id: pkg.id ?? pkg.code,
        coins: pkg.coins,
        amount: pkg.price_idr ?? pkg.price,
        payment_method: "qris",
      });
      if (res.success) {
        toast.success("Order Top-Up berhasil dibuat!");
        const redirectUrl =
          res.data?.redirect_url || res.data?.snap_url || res.data?.payment_url;
        if (redirectUrl && typeof window !== "undefined") {
          window.open(redirectUrl, "_blank", "noopener,noreferrer");
        }
        const hRes = await apiGet("reader/topup/history", undefined, {
          forceRefresh: true,
        });
        if (hRes.success) {
          setTopupHistory(
            Array.isArray(hRes.data)
              ? hRes.data
              : Array.isArray(hRes.data?.orders)
              ? hRes.data.orders
              : []
          );
        }
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal membuat order top-up");
      }
    } finally {
      setIsCreatingOrder(false);
    }
  };

  const handleUploadProof = async (orderId: string, file?: File) => {
    if (!file) return;
    const form = new FormData();
    form.append("file", file);
    form.append("order_id", orderId);
    const res = await apiPost(`topup/${orderId}/proof`, form);
    if (res.success) {
      toast.success("Bukti pembayaran berhasil diunggah!");
      const hRes = await apiGet("reader/topup/history", undefined, {
        forceRefresh: true,
      });
      if (hRes.success && Array.isArray(hRes.data)) setTopupHistory(hRes.data);
    } else {
      toast.error(res.message || "Gagal mengunggah bukti pembayaran");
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
            <WalletIcon
              style={{ color: tokens.accent }}
              className="w-6 h-6"
            />
            <span>Dompet Koin & Top-Up</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Kelola saldo koin, pantau Tier Reader/Author, dan lihat riwayat transaksi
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
                <span>{Number(coins).toLocaleString("id-ID")} Koin</span>
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-xs pt-1"
              >
                Lifetime XP:{" "}
                <strong style={{ color: tokens.accent }}>
                  {Number(
                    user?.lifetime_xp ?? user?.xp ?? 0
                  ).toLocaleString("id-ID")}{" "}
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
                  Tier Saat Ini:{" "}
                  <strong className="uppercase">
                    {tierProgress?.current_tier || user?.author_tier || "Bronze"}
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
              Tingkatkan aktivitas baca, misi, dan publikasi karya untuk membuka benefit eksklusif tiap tier.
            </p>
          </div>
        </div>

        {/* Top-Up Packages */}
        <section className="space-y-3">
          <h2 className="font-display text-lg font-extrabold flex items-center gap-2">
            <PlusCircle
              style={{ color: tokens.accent }}
              className="w-5 h-5"
            />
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
                    <span>{Number(pkg.coins ?? 0).toLocaleString("id-ID")} Koin</span>
                  </div>
                  {pkg.bonus_coins > 0 && (
                    <div className="text-[11px] font-bold text-emerald-400">
                      + Bonus {pkg.bonus_coins} Koin
                    </div>
                  )}
                </div>

                <button
                  onClick={() => handleCreateTopup(pkg)}
                  disabled={isCreatingOrder}
                  className="pop-btn-primary w-full py-2.5 text-xs cursor-pointer"
                >
                  Rp{" "}
                  {Number(pkg.price_idr ?? pkg.price ?? 0).toLocaleString(
                    "id-ID"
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
              <Sparkles
                style={{ color: tokens.accent }}
                className="w-4 h-4"
              />
              <span>Status Order Top-Up</span>
            </h2>
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {topupHistory.map((ord: any, idx: number) => {
                const orderId = ord.order_id || ord.id;
                const status = String(ord.status || "pending").toLowerCase();
                return (
                  <div
                    key={orderId ?? idx}
                    className="py-3 flex flex-wrap items-center justify-between gap-3 text-xs"
                  >
                    <div>
                      <div className="font-extrabold">
                        Order #{orderId} — {ord.coins} Koin
                      </div>
                      <div style={{ color: tokens.textSecondary }}>
                        Status: <strong className="uppercase">{status}</strong>
                      </div>
                    </div>

                    {status === "pending" ? (
                      <label
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3 py-1.5 rounded-xl border font-bold inline-flex items-center gap-1.5 cursor-pointer"
                      >
                        <Upload className="w-3.5 h-3.5" />
                        <span>Upload Bukti Bayar</span>
                        <input
                          type="file"
                          accept="image/*"
                          className="hidden"
                          onChange={(e) =>
                            handleUploadProof(
                              String(orderId),
                              e.target.files?.[0]
                            )
                          }
                        />
                      </label>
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
          {transactions.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="py-6 text-center text-xs"
            >
              Belum ada mutasi transaksi koin.
            </div>
          ) : (
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {transactions.map((tx: any, idx: number) => {
                const amt = Number(tx.amount ?? 0);
                return (
                  <div
                    key={tx.id ?? idx}
                    className="py-3 flex items-center justify-between text-xs"
                  >
                    <div>
                      <div className="font-bold">
                        {tx.description || tx.type || "Transaksi Koin"}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px]"
                      >
                        {tx.created_at
                          ? new Date(tx.created_at).toLocaleString("id-ID")
                          : ""}
                      </div>
                    </div>
                    <span
                      className={`font-extrabold ${
                        amt >= 0 ? "text-emerald-400" : "text-rose-400"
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
    </AppShell>
  );
}

