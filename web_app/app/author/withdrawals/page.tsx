"use client";

import React, { useEffect, useState } from "react";
import { Banknote, Coins, Send, History } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function AuthorWithdrawalsPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [withdrawals, setWithdrawals] = useState<any[]>([]);
  const [amount, setAmount] = useState<number>(100);
  const [bankName, setBankName] = useState("BCA");
  const [accountNumber, setAccountNumber] = useState("");
  const [accountHolder, setAccountHolder] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);

  const loadWithdrawals = async () => {
    const res = await apiGet("author/withdrawals", undefined, {
      forceRefresh: true,
    });
    if (res.success) {
      setWithdrawals(
        Array.isArray(res.data)
          ? res.data
          : Array.isArray(res.data?.withdrawals)
          ? res.data.withdrawals
          : []
      );
    }
  };

  useEffect(() => {
    loadWithdrawals();
  }, []);

  const handleRequestWithdrawal = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!accountNumber.trim() || !accountHolder.trim() || amount <= 0) {
      toast.error("Lengkapi nomor rekening, nama pemilik, dan nominal penarikan");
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
        toast.success("Permintaan penarikan dana berhasil dikirim!");
        setAccountNumber("");
        await loadWithdrawals();
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal mengajukan penarikan dana");
      }
    } finally {
      setIsSubmitting(false);
    }
  };

  const coins = user?.coins ?? user?.coin_balance ?? 0;

  return (
    <AppShell>
      <div className="space-y-6 max-w-4xl mx-auto">
        <div>
          <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
            <Banknote style={{ color: tokens.accent }} className="w-6 h-6" />
            <span>Penarikan Pendapatan Author (Withdrawal)</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Cairkan penghasilan koin dari pembaca ke rekening Bank atau E-Wallet pilihanmu
          </p>
        </div>

        {/* Balance Card */}
        <div className="pop-card p-6 flex items-center justify-between">
          <div>
            <div
              style={{ color: tokens.textSecondary }}
              className="text-xs font-bold uppercase"
            >
              Saldo Koin Tersedia
            </div>
            <div className="font-display text-3xl font-black text-amber-400 flex items-center gap-2 mt-1">
              <Coins className="w-7 h-7" />
              <span>{Number(coins).toLocaleString("id-ID")} Koin</span>
            </div>
          </div>
        </div>

        {/* Request Form */}
        <form
          onSubmit={handleRequestWithdrawal}
          className="pop-card p-6 space-y-4"
        >
          <h2 className="font-display font-extrabold text-base">
            Ajukan Penarikan Baru
          </h2>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Bank / E-Wallet Tujuan
              </label>
              <select
                value={bankName}
                onChange={(e) => setBankName(e.target.value)}
                className="pop-input w-full text-xs font-bold"
              >
                <option value="BCA">Bank BCA</option>
                <option value="Mandiri">Bank Mandiri</option>
                <option value="BRI">Bank BRI</option>
                <option value="BNI">Bank BNI</option>
                <option value="GoPay">GoPay</option>
                <option value="OVO">OVO</option>
                <option value="DANA">DANA</option>
              </select>
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Jumlah Koin yang Ditarik
              </label>
              <input
                type="number"
                min={10}
                required
                value={amount}
                onChange={(e) => setAmount(Number(e.target.value))}
                className="pop-input w-full text-xs"
              />
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Nomor Rekening / Nomor E-Wallet
              </label>
              <input
                type="text"
                required
                value={accountNumber}
                onChange={(e) => setAccountNumber(e.target.value)}
                placeholder="Contoh: 1234567890"
                className="pop-input w-full text-xs"
              />
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Nama Pemilik Rekening
              </label>
              <input
                type="text"
                required
                value={accountHolder}
                onChange={(e) => setAccountHolder(e.target.value)}
                placeholder="Nama sesuai buku tabungan / akun"
                className="pop-input w-full text-xs"
              />
            </div>
          </div>

          <button
            type="submit"
            disabled={isSubmitting}
            className="pop-btn-primary px-6 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Send className="w-4 h-4" />
            <span>
              {isSubmitting ? "Mengirim Pengajuan..." : "Kirim Pengajuan Penarikan"}
            </span>
          </button>
        </form>

        {/* Withdrawal History */}
        <section className="pop-card p-6 space-y-3">
          <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
            <History style={{ color: tokens.accent }} className="w-4 h-4" />
            <span>Riwayat Penarikan Dana ({withdrawals.length})</span>
          </h2>
          {withdrawals.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="py-6 text-center text-xs"
            >
              Belum ada riwayat penarikan dana.
            </div>
          ) : (
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {withdrawals.map((w: any, idx: number) => (
                <div
                  key={w.id ?? idx}
                  className="py-3 flex items-center justify-between text-xs"
                >
                  <div>
                    <div className="font-bold">
                      {w.bank_name} — {w.account_number} ({w.account_name || w.account_holder})
                    </div>
                    <div style={{ color: tokens.textSecondary }}>
                      {w.created_at
                        ? new Date(w.created_at).toLocaleDateString("id-ID")
                        : ""}
                    </div>
                  </div>
                  <div className="text-right">
                    <div className="font-extrabold text-amber-400">
                      {Number(w.amount ?? 0).toLocaleString("id-ID")} Koin
                    </div>
                    <div className="text-[10px] uppercase font-bold">
                      {w.status || "pending"}
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </section>
      </div>
    </AppShell>
  );
}

