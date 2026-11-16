"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Banknote,
  Coins,
  Send,
  History,
  ShieldCheck,
  Sparkles,
  Info,
  Clock,
  CheckCircle2,
  XCircle,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { formatRupiah } from "@/lib/qris-helper";

const BANK_OPTIONS = [
  { value: "BCA", label: "Bank BCA" },
  { value: "Mandiri", label: "Bank Mandiri" },
  { value: "BNI", label: "Bank BNI" },
  { value: "BRI", label: "Bank BRI" },
  { value: "CIMB", label: "CIMB Niaga" },
  { value: "Permata", label: "Bank Permata" },
  { value: "Jago", label: "Bank Jago" },
  { value: "SeaBank", label: "SeaBank" },
  { value: "GoPay", label: "GoPay" },
  { value: "OVO", label: "OVO" },
  { value: "DANA", label: "DANA" },
  { value: "ShopeePay", label: "ShopeePay" },
];

export default function AuthorWithdrawalsPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const [withdrawals, setWithdrawals] = useState<any[]>([]);
  const [walletRules, setWalletRules] = useState<any>(null);
  const [amount, setAmount] = useState<number>(1000);
  const [bankName, setBankName] = useState("BCA");
  const [accountNumber, setAccountNumber] = useState("");
  const [accountHolder, setAccountHolder] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);

  const loadData = async () => {
    const [wRes, rRes] = await Promise.all([
      apiGet("author/withdrawals", undefined, { forceRefresh: true }),
      apiGet("wallet"),
    ]);
    if (wRes.success) {
      setWithdrawals(
        Array.isArray(wRes.data)
          ? wRes.data
          : Array.isArray(wRes.data?.withdrawals)
          ? wRes.data.withdrawals
          : []
      );
    }
    if (rRes.success && rRes.data) {
      setWalletRules(rRes.data);
    }
  };

  useEffect(() => {
    loadData();
  }, []);

  const coins = Number(
    user?.coins ?? user?.coin_balance ?? walletRules?.coin_balance ?? 0
  );
  const isPro = Boolean(walletRules?.is_author_pro ?? user?.is_author_pro);
  const exchangeRate = Number(walletRules?.coin_to_idr_rate ?? 80);
  const minCoins = Number(walletRules?.min_withdrawal_coins ?? 1000);
  const platformFeePercent = isPro
    ? 0
    : Number(walletRules?.platform_fee_percent ?? 20);

  const grossIdr = Math.max(0, amount * exchangeRate);
  const feeIdr = Math.round(grossIdr * (platformFeePercent / 100));
  const netIdr = Math.max(0, grossIdr - feeIdr);

  const handleRequestWithdrawal = async (e: React.FormEvent) => {
    e.preventDefault();
    if (amount < minCoins) {
      toast.error(
        `Minimum penarikan adalah ${minCoins.toLocaleString(
          "id-ID"
        )} koin (Rp ${formatRupiah(minCoins * exchangeRate)})`
      );
      return;
    }
    if (amount > coins) {
      toast.error("Saldo koin Anda tidak mencukupi");
      return;
    }
    if (!accountNumber.trim() || !accountHolder.trim()) {
      toast.error("Lengkapi nomor rekening dan nama pemilik akun");
      return;
    }

    setIsSubmitting(true);
    try {
      const res = await apiPost("author/withdrawals", {
        amount: Number(amount),
        bank_name: bankName,
        account_number: accountNumber.trim(),
        account_name: accountHolder.trim(),
        account_holder: accountHolder.trim(),
      });
      if (res.success) {
        toast.success("Pengajuan penarikan dana berhasil dikirim!");
        setAccountNumber("");
        await loadData();
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal mengajukan penarikan dana");
      }
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <AppShell>
      <div className="space-y-6 max-w-4xl mx-auto">
        {/* Header */}
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div>
            <h1 className="font-display text-2xl font-black flex items-center gap-2">
              <Banknote style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>Penarikan Dana Author (Withdrawal)</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Cairkan royalti koin karyamu ke rekening Bank atau E-Wallet (Proses 1-3 hari kerja)
            </p>
          </div>

          <Link
            href="/author/pro"
            style={{
              backgroundColor: isPro ? "rgba(16, 185, 129, 0.15)" : tokens.surfaceAlt,
              borderColor: isPro ? "rgba(16, 185, 129, 0.3)" : tokens.border,
            }}
            className="px-3.5 py-2 rounded-xl border-[1.5px] text-xs font-bold flex items-center gap-2 hover:opacity-90"
          >
            <Sparkles className="w-4 h-4 text-amber-500" />
            <span>
              {isPro
                ? "Author Pro: 0% Biaya Platform"
                : "Upgrade Pro untuk 0% Biaya"}
            </span>
          </Link>
        </div>

        {/* Balance & Rate Information Cards */}
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          <div className="pop-card p-5 space-y-1">
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] font-bold uppercase tracking-wider"
            >
              Saldo Koin Tersedia
            </div>
            <div className="font-display text-2xl font-black text-amber-500 flex items-center gap-1.5">
              <Coins className="w-6 h-6" />
              <span>{coins.toLocaleString("id-ID")} Koin</span>
            </div>
            <div style={{ color: tokens.textSecondary }} className="text-xs pt-1">
              Estimasi Total:{" "}
              <strong>Rp {formatRupiah(coins * exchangeRate)}</strong>
            </div>
          </div>

          <div className="pop-card p-5 space-y-1">
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] font-bold uppercase tracking-wider"
            >
              Kurs & Ketentuan Platform
            </div>
            <div className="font-display text-base font-extrabold">
              1 Koin = Rp {exchangeRate}
            </div>
            <div style={{ color: tokens.textSecondary }} className="text-xs">
              Min. Tarik:{" "}
              <strong>
                {minCoins} Koin (Rp {formatRupiah(minCoins * exchangeRate)})
              </strong>
            </div>
          </div>

          <div className="pop-card p-5 space-y-1">
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] font-bold uppercase tracking-wider"
            >
              Potongan Bagi Hasil (Fee)
            </div>
            <div
              className={`font-display text-base font-extrabold ${
                isPro ? "text-emerald-500" : "text-amber-500"
              }`}
            >
              {isPro ? "0% (Bebas Potongan)" : "20% Biaya Platform"}
            </div>
            <div style={{ color: tokens.textSecondary }} className="text-xs">
              {isPro
                ? "Keuntungan penuh untuk Author Pro"
                : "Bisa 0% dengan langganan Author Pro"}
            </div>
          </div>
        </div>

        {/* Withdrawal Request Form */}
        <form
          onSubmit={handleRequestWithdrawal}
          className="pop-card p-6 space-y-5"
        >
          <div className="border-b pb-3" style={{ borderColor: tokens.border }}>
            <h2 className="font-display font-extrabold text-base">
              Formulir Penarikan Dana Baru
            </h2>
            <div style={{ color: tokens.textSecondary }} className="text-xs">
              Pastikan data nama rekening cocok dengan nama pemilik akun perbankan / E-Wallet Anda.
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Metode Pembayaran (Bank / E-Wallet)
              </label>
              <select
                value={bankName}
                onChange={(e) => setBankName(e.target.value)}
                className="pop-input w-full text-xs font-bold"
              >
                {BANK_OPTIONS.map((opt) => (
                  <option key={opt.value} value={opt.value}>
                    {opt.label}
                  </option>
                ))}
              </select>
            </div>

            <div className="space-y-1.5">
              <div className="flex items-center justify-between">
                <label className="block text-xs font-bold">
                  Jumlah Koin yang Ditarik
                </label>
                <button
                  type="button"
                  onClick={() => setAmount(Math.max(0, coins))}
                  style={{ color: tokens.accent }}
                  className="text-[11px] font-bold hover:underline"
                >
                  Tarik Semua
                </button>
              </div>
              <input
                type="number"
                min={minCoins}
                max={coins >= minCoins ? coins : undefined}
                required
                value={amount}
                onChange={(e) => setAmount(Number(e.target.value))}
                className="pop-input w-full text-xs"
              />
              {coins < minCoins ? (
                <p
                  style={{ color: tokens.danger }}
                  className="text-[11px] font-bold pt-1"
                >
                  Saldo koinmu ({coins.toLocaleString("id-ID")}) belum memenuhi batas minimum penarikan ({minCoins.toLocaleString("id-ID")} koin). Kurang {(minCoins - coins).toLocaleString("id-ID")} koin lagi.
                </p>
              ) : amount < minCoins ? (
                <p
                  style={{ color: tokens.danger }}
                  className="text-[11px] font-bold pt-1"
                >
                  Minimum penarikan adalah {minCoins.toLocaleString("id-ID")} koin.
                </p>
              ) : amount > coins ? (
                <p
                  style={{ color: tokens.danger }}
                  className="text-[11px] font-bold pt-1"
                >
                  Nominal melebihi saldo tersedia ({coins.toLocaleString("id-ID")} koin).
                </p>
              ) : null}
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Nomor Rekening / No. HP E-Wallet
              </label>
              <input
                type="text"
                required
                value={accountNumber}
                onChange={(e) => setAccountNumber(e.target.value)}
                placeholder="Contoh: 08123456789 / 5420123456"
                className="pop-input w-full text-xs"
              />
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Nama Lengkap Pemilik Akun
              </label>
              <input
                type="text"
                required
                value={accountHolder}
                onChange={(e) => setAccountHolder(e.target.value)}
                placeholder="Nama sesuai rekening / KTP"
                className="pop-input w-full text-xs"
              />
            </div>
          </div>

          {/* Real-time Calculation Breakdown Box */}
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-4 rounded-xl border-[1.5px] space-y-2 text-xs"
          >
            <div className="font-bold text-[11px] uppercase tracking-wider opacity-75">
              Rincian Perhitungan Penarikan:
            </div>
            <div className="flex justify-between">
              <span>Nilai Kotor ({amount} Koin × Rp {exchangeRate}):</span>
              <span className="font-bold">Rp {formatRupiah(grossIdr)}</span>
            </div>
            <div className="flex justify-between">
              <span>Potongan Platform ({platformFeePercent}%):</span>
              <span className={feeIdr > 0 ? "text-rose-500 font-bold" : "text-emerald-500 font-bold"}>
                {feeIdr > 0 ? `- Rp ${formatRupiah(feeIdr)}` : "Rp 0 (Bebas Potongan)"}
              </span>
            </div>
            <div
              className="border-t pt-2 flex justify-between font-black text-sm"
              style={{ borderColor: tokens.border }}
            >
              <span>Estimasi Bersih yang Masuk Rekening:</span>
              <span className="text-amber-500 font-black">
                Rp {formatRupiah(netIdr)}
              </span>
            </div>
          </div>

          <button
            type="submit"
            disabled={isSubmitting || coins < minCoins || amount < minCoins || amount > coins}
            className="pop-btn-primary px-6 py-2.5 text-xs flex items-center justify-center gap-2 cursor-pointer shadow-[3px_3px_0px_rgba(29,22,17,0.3)] disabled:opacity-50 disabled:cursor-not-allowed"
          >
            <Send className="w-4 h-4" />
            <span>
              {isSubmitting
                ? "Mengirim Pengajuan..."
                : coins < minCoins
                ? `Saldo Kurang (Min. ${minCoins.toLocaleString("id-ID")} Koin)`
                : "Kirim Pengajuan Penarikan"}
            </span>
          </button>
        </form>

        {/* Withdrawal History Table */}
        <section className="pop-card p-6 space-y-4">
          <h2 className="font-display font-extrabold text-base flex items-center gap-2">
            <History style={{ color: tokens.accent }} className="w-5 h-5" />
            <span>Riwayat Pengajuan Penarikan ({withdrawals.length})</span>
          </h2>

          {withdrawals.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="py-8 text-center text-xs"
            >
              Belum ada riwayat penarikan dana.
            </div>
          ) : (
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {withdrawals.map((w: any, idx: number) => {
                const statusStr = String(w.status || "pending").toLowerCase();
                const isApproved =
                  statusStr === "approved" ||
                  statusStr === "completed" ||
                  statusStr === "success";
                const isRejected = statusStr === "rejected";

                return (
                  <div
                    key={w.id ?? idx}
                    className="py-3.5 flex flex-col sm:flex-row sm:items-center justify-between gap-2 text-xs"
                  >
                    <div className="space-y-0.5">
                      <div className="font-extrabold flex items-center gap-2">
                        <span>{w.bank_name} • {w.account_number}</span>
                        <span className="font-medium opacity-80">
                          ({w.account_name || w.account_holder})
                        </span>
                      </div>
                      <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                        Diajukan pada{" "}
                        {w.created_at
                          ? new Date(w.created_at).toLocaleString("id-ID")
                          : "-"}
                      </div>
                    </div>

                    <div className="flex sm:flex-col items-center sm:items-end justify-between sm:justify-center gap-1">
                      <div className="font-black text-amber-500 text-sm">
                        {Number(w.amount ?? 0).toLocaleString("id-ID")} Koin
                      </div>
                      <span
                        className={`px-2 py-0.5 rounded-md border text-[10px] font-black uppercase tracking-wider flex items-center gap-1 ${
                          isApproved
                            ? "bg-emerald-500/15 text-emerald-500 border-emerald-500/30"
                            : isRejected
                            ? "bg-rose-500/15 text-rose-500 border-rose-500/30"
                            : "bg-amber-500/15 text-amber-500 border-amber-500/30"
                        }`}
                      >
                        {isApproved ? (
                          <CheckCircle2 className="w-3 h-3" />
                        ) : isRejected ? (
                          <XCircle className="w-3 h-3" />
                        ) : (
                          <Clock className="w-3 h-3" />
                        )}
                        <span>{w.status || "Menunggu"}</span>
                      </span>
                    </div>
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
