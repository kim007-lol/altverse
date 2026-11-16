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
import { formatRupiah } from "@/lib/qris-helper";

interface ProPackage {
  id: string;
  name: string;
  duration_days: number;
  price_idr: number;
  monthly_equivalent_idr: number;
  badge: string;
  is_lifetime: boolean;
}

const PRO_PACKAGES: ProPackage[] = [
  {
    id: "pro_1m",
    name: "Paket Bulanan (1 Bulan)",
    duration_days: 30,
    price_idr: 29000,
    monthly_equivalent_idr: 29000,
    badge: "COBA PRO",
    is_lifetime: false,
  },
  {
    id: "pro_3m",
    name: "Paket Musiman (3 Bulan)",
    duration_days: 90,
    price_idr: 75000,
    monthly_equivalent_idr: 25000,
    badge: "HEMAT 14% • PALING LARIS",
    is_lifetime: false,
  },
  {
    id: "pro_12m",
    name: "Paket Tahunan (12 Bulan)",
    duration_days: 365,
    price_idr: 249000,
    monthly_equivalent_idr: 20750,
    badge: "HEMAT 28% • PRO CREATOR",
    is_lifetime: false,
  },
  {
    id: "pro_lifetime",
    name: "Paket Lifetime (Selamanya)",
    duration_days: 36500,
    price_idr: 499000,
    monthly_equivalent_idr: 0,
    badge: "SEKALI BAYAR SELAMANYA",
    is_lifetime: true,
  },
];

export default function AuthorProPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const [status, setStatus] = useState<any>(null);
  const [selectedPackageId, setSelectedPackageId] = useState<string>("pro_3m");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [qrisModalOpen, setQrisModalOpen] = useState(false);
  const [activeOrder, setActiveOrder] = useState<{
    order_id: string;
    package_name: string;
    total_transfer_idr: number;
  } | null>(null);
  const [isUploadingProof, setIsUploadingProof] = useState(false);
  const creatingOrder = useRef(false);
  const uploadingProof = useRef(false);

  const fetchStatus = async () => {
    const res = await apiGet("author/pro/status");
    if (res.success && res.data) setStatus(res.data);
  };

  useEffect(() => {
    fetchStatus();
  }, []);

  const proPackages: ProPackage[] =
    Array.isArray(status?.packages) && status.packages.length > 0
      ? status.packages
      : PRO_PACKAGES;

  const selectedPackage =
    proPackages.find((p) => p.id === selectedPackageId) ?? proPackages[1] ?? proPackages[0];

  const handleOpenPayment = async () => {
    if (!user) {
      toast.info("Silakan masuk terlebih dahulu");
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
        toast.error(res.success ? "Data order pembayaran tidak lengkap. Coba lagi." : res.message || "Gagal membuat order pembayaran");
        return;
      }
      setActiveOrder({
        order_id: orderId,
        package_name: res.data.package_name || selectedPackage.name,
        total_transfer_idr: amount,
      });
      setQrisModalOpen(true);
    } catch {
      toast.error("Gagal membuat order pembayaran. Coba lagi.");
    } finally {
      creatingOrder.current = false;
      setIsSubmitting(false);
    }
  };

  const handleUploadProof = async (file: File): Promise<boolean> => {
    if (uploadingProof.current) return false;
    if (!activeOrder?.order_id) {
      toast.error("Order pembayaran tidak ditemukan. Buat order terlebih dahulu.");
      return false;
    }
    uploadingProof.current = true;
    setIsUploadingProof(true);
    try {
      const form = new FormData();
      form.append("file", file);
      const res = await apiPost(`topup/${encodeURIComponent(activeOrder.order_id)}/proof`, form);
      if (!res.success) {
        toast.error(res.message || "Gagal mengunggah bukti transfer");
        return false;
      }
      toast.success("Bukti transfer berhasil dikirim ke Admin!");
      setQrisModalOpen(false);
      // Refresh failures must not turn an accepted proof into a retryable upload.
      await Promise.allSettled([fetchStatus(), refreshProfile()]);
      return true;
    } catch {
      toast.error("Gagal mengunggah bukti transfer. Coba lagi.");
      return false;
    } finally {
      uploadingProof.current = false;
      setIsUploadingProof(false);
    }
  };

  const isPro = Boolean(status?.is_author_pro ?? user?.is_author_pro);
  const daysLeft = status?.days_left ?? 0;
  const expiryDate = status?.author_pro_until
    ? new Date(status.author_pro_until).toLocaleDateString("id-ID", {
        day: "numeric",
        month: "long",
        year: "numeric",
      })
    : null;

  return (
    <AppShell>
      <div className="max-w-4xl mx-auto space-y-6">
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
                    Altverse Author Pro
                  </h1>
                  {isPro && (
                    <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold bg-amber-400 text-zinc-950 uppercase">
                      PRO ACTIVE
                    </span>
                  )}
                </div>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  Buka fitur AU Modern Phone interaktif, nikmati 0% potongan bagi hasil, dan maksimalkan royaltimu.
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
                <div className="text-[11px] opacity-75">Masa Aktif Pro:</div>
                <div style={{ color: tokens.accent }} className="font-extrabold">
                  {daysLeft > 1000 ? "Lifetime (Selamanya)" : `${daysLeft} Hari (${expiryDate})`}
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
                Modern Phone Studio
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                Akses tanpa batas simulator HP: Lockscreen PIN, InstaFeed, Notes, Call, Chat, & Percabangan Alur.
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
                0% Potongan Bagi Hasil
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                Penarikan dana 100% koin tanpa potongan platform fee 20% (kurs Rp 80 per koin penuh).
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
                Harga Koin & Banner Profil
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                Bebas pasang harga episode hingga 100 koin + kustomisasi banner author di profil & karya.
              </p>
            </div>
          </div>
        </div>

        {/* Package Selection Section */}
        <section className="space-y-4">
          <div className="flex items-center justify-between">
            <div>
              <h2 className="font-display text-lg font-extrabold">
                Pilih Paket Langganan Pro
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Bayar aman via Dynamic QRIS dan konfirmasi melalui unggah bukti transfer di aplikasi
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
                          Rp {formatRupiah(pkg.monthly_equivalent_idr)} / bulan
                        </div>
                      ) : (
                        <div className="text-[11px] font-bold text-emerald-500">
                          Akses Selamanya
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
                          <span>Dipilih</span>
                        </>
                      ) : (
                        <span>Pilih Paket</span>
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
                Total pembayaran:{" "}
                <strong className="text-amber-500 font-extrabold text-sm">
                  Rp {formatRupiah(selectedPackage.price_idr)}
                </strong>{" "}
                (Tanpa biaya admin tersembunyi)
              </div>
            </div>

            <button
              onClick={handleOpenPayment}
              disabled={isSubmitting}
              className="pop-btn-primary w-full sm:w-auto px-7 py-3 text-sm flex items-center justify-center gap-2 cursor-pointer shadow-[3px_3px_0px_rgba(29,22,17,0.35)]"
            >
              <Zap className="w-4 h-4" />
              <span>
                {isSubmitting ? "Menyiapkan QRIS..." : "Bayar Sekarang via QRIS"}
              </span>
              <ArrowRight className="w-4 h-4" />
            </button>
          </div>
        </section>

        {/* Benefits Comparison Table */}
        <div className="pop-card p-6 space-y-4">
          <h3 className="font-display font-extrabold text-base flex items-center gap-2">
            <ShieldCheck style={{ color: tokens.accent }} className="w-5 h-5" />
            <span>Perbandingan Fitur: Free Author vs Author Pro</span>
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
                  <th className="p-3">Fitur Platform</th>
                  <th className="p-3 text-center">Free Author</th>
                  <th className="p-3 text-center" style={{ color: tokens.accent }}>
                    Author Pro
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y" style={{ borderColor: tokens.border }}>
                <tr>
                  <td className="p-3 font-semibold">Simulator HP AU Modern (4-Tab)</td>
                  <td className="p-3 text-center text-zinc-500">Maks. 1 Karya</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    Tanpa Batas
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">Potongan Biaya Penarikan (Fee)</td>
                  <td className="p-3 text-center text-rose-500">20% Platform Fee</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    0% (Bagi Hasil 100%)
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">Batas Harga Koin per Episode</td>
                  <td className="p-3 text-center text-zinc-500">Maks. 15 Koin</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    Bebas hingga 100 Koin
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">Kustomisasi Banner Profil</td>
                  <td className="p-3 text-center text-zinc-500">Tidak Tersedia</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    Tersedia Bebas
                  </td>
                </tr>
                <tr>
                  <td className="p-3 font-semibold">Lencana Pro & Prioritas Rekomendasi FYP</td>
                  <td className="p-3 text-center text-zinc-500">Standar</td>
                  <td className="p-3 text-center font-extrabold text-emerald-500">
                    Prioritas Tinggi
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      {/* Dynamic QRIS Modal */}
      <QrisPaymentModal
        key={activeOrder?.order_id ?? "no-order"}
        isOpen={qrisModalOpen && Boolean(activeOrder)}
        onClose={() => { if (!uploadingProof.current) setQrisModalOpen(false); }}
        title="Pembayaran Author Pro"
        packageName={activeOrder?.package_name ?? selectedPackage.name}
        amountIdr={activeOrder?.total_transfer_idr ?? 0}
        userName={user?.display_name || user?.name || user?.username || "Author"}
        orderId={activeOrder?.order_id}
        onUploadProof={handleUploadProof}
        isUploadingProof={isUploadingProof}
      />
    </AppShell>
  );
}
