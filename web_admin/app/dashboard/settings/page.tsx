"use client";

import { useState } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { api } from "@/lib/api";
import { toast } from "sonner";
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { Badge } from "@/components/ui/badge";
import { ConfirmDialog } from "@/components/shared/confirm-dialog";
import { apiErrorMessage } from "@/lib/utils";
import { externalDomainListError } from "@/lib/external-link-policy";
import { AIStudioSettingsPanel } from "@/components/shared/ai-studio-settings-panel";
import { Save, RotateCcw, Plus, Trash2, Coins, Sparkles } from "lucide-react";

interface CoinPackage {
  id: string;
  name: string;
  coins: number;
  bonus: number;
  price_idr: number;
}

interface AuthorProPackage {
  id: string;
  name: string;
  duration_days: number;
  price_idr: number;
  monthly_equivalent_idr: number;
  badge: string;
  is_lifetime: boolean;
}

interface Settings {
  min_withdrawal_idr: number;
  platform_fee_percent: number;
  max_tips_per_day: number;
  maintenance_mode: boolean;
  coin_to_idr_rate: number;
  max_image_mb: number;
  max_audio_mb: number;
  image_max_edge: number;
  image_jpeg_quality: number;
  audio_max_seconds: number;
  audio_bitrate_kbps: number;
  media_compress: boolean;
  coin_packages: CoinPackage[];
  author_pro_packages: AuthorProPackage[];
  external_trusted_domains: string[];
  external_blocked_domains: string[];
  external_shortener_domains: string[];
  external_allow_custom_domains: boolean;
}

const DEFAULT_COIN_PACKAGES: CoinPackage[] = [
  { id: "pkg_100", name: "Starter Pack", coins: 100, bonus: 0, price_idr: 15000 },
  { id: "pkg_300", name: "Popular Pack", coins: 300, bonus: 30, price_idr: 42000 },
  { id: "pkg_500", name: "Value Pack", coins: 500, bonus: 75, price_idr: 65000 },
  { id: "pkg_1000", name: "Mega Pack", coins: 1000, bonus: 200, price_idr: 120000 },
  { id: "pkg_2500", name: "Sultan Pack", coins: 2500, bonus: 600, price_idr: 275000 },
];

const DEFAULT_PRO_PACKAGES: AuthorProPackage[] = [
  {
    id: "pro_1m",
    name: "Author Pro 1 Bulan",
    duration_days: 30,
    price_idr: 29000,
    monthly_equivalent_idr: 29000,
    badge: "Fleksibel",
    is_lifetime: false,
  },
  {
    id: "pro_3m",
    name: "Author Pro 3 Bulan",
    duration_days: 90,
    price_idr: 75000,
    monthly_equivalent_idr: 25000,
    badge: "Hemat 14%",
    is_lifetime: false,
  },
  {
    id: "pro_12m",
    name: "Author Pro 1 Tahun",
    duration_days: 365,
    price_idr: 249000,
    monthly_equivalent_idr: 20750,
    badge: "PALING HEMAT (28%)",
    is_lifetime: false,
  },
  {
    id: "pro_lifetime",
    name: "Author Pro Lifetime (Selamanya)",
    duration_days: 36500,
    price_idr: 499000,
    monthly_equivalent_idr: 0,
    badge: "LIFETIME • SEKALI BAYAR SELAMANYA",
    is_lifetime: true,
  },
];

const DEFAULTS: Settings = {
  min_withdrawal_idr: 80000,
  platform_fee_percent: 20,
  max_tips_per_day: 20,
  maintenance_mode: false,
  coin_to_idr_rate: 80,
  max_image_mb: 8,
  max_audio_mb: 12,
  image_max_edge: 2048,
  image_jpeg_quality: 88,
  audio_max_seconds: 600,
  audio_bitrate_kbps: 128,
  media_compress: true,
  coin_packages: DEFAULT_COIN_PACKAGES,
  author_pro_packages: DEFAULT_PRO_PACKAGES,
  external_trusted_domains: ["pages.dev", "workers.dev", "vercel.app", "netlify.app", "github.io", "gitlab.io", "web.app", "firebaseapp.com", "au.jeanverseis.com", "carrd.co", "itch.io", "neocities.org"],
  external_blocked_domains: [],
  external_shortener_domains: ["bit.ly", "tinyurl.com", "t.co", "s.id", "shorturl.at", "cutt.ly", "rb.gy", "is.gd"],
  external_allow_custom_domains: true,
};

function mergeDefaults(raw: Partial<Settings> | undefined): Settings {
  if (!raw) return DEFAULTS;
  return {
    min_withdrawal_idr: raw.min_withdrawal_idr ?? DEFAULTS.min_withdrawal_idr,
    platform_fee_percent: raw.platform_fee_percent ?? DEFAULTS.platform_fee_percent,
    max_tips_per_day: raw.max_tips_per_day ?? DEFAULTS.max_tips_per_day,
    maintenance_mode: raw.maintenance_mode ?? DEFAULTS.maintenance_mode,
    coin_to_idr_rate: raw.coin_to_idr_rate ?? DEFAULTS.coin_to_idr_rate,
    max_image_mb: raw.max_image_mb ?? DEFAULTS.max_image_mb,
    max_audio_mb: raw.max_audio_mb ?? DEFAULTS.max_audio_mb,
    image_max_edge: raw.image_max_edge ?? DEFAULTS.image_max_edge,
    image_jpeg_quality: raw.image_jpeg_quality ?? DEFAULTS.image_jpeg_quality,
    audio_max_seconds: raw.audio_max_seconds ?? DEFAULTS.audio_max_seconds,
    audio_bitrate_kbps: raw.audio_bitrate_kbps ?? DEFAULTS.audio_bitrate_kbps,
    media_compress: raw.media_compress ?? DEFAULTS.media_compress,
    external_trusted_domains: raw.external_trusted_domains ?? DEFAULTS.external_trusted_domains,
    external_blocked_domains: raw.external_blocked_domains ?? DEFAULTS.external_blocked_domains,
    external_shortener_domains: raw.external_shortener_domains ?? DEFAULTS.external_shortener_domains,
    external_allow_custom_domains: raw.external_allow_custom_domains ?? DEFAULTS.external_allow_custom_domains,
    coin_packages:
      raw.coin_packages && raw.coin_packages.length > 0
        ? raw.coin_packages
        : DEFAULT_COIN_PACKAGES,
    author_pro_packages:
      raw.author_pro_packages && raw.author_pro_packages.length > 0
        ? raw.author_pro_packages
        : DEFAULT_PRO_PACKAGES,
  };
}

export default function SettingsPage() {
  const qc = useQueryClient();
  const [draft, setDraft] = useState<Settings | null>(null);
  const [confirmMaint, setConfirmMaint] = useState(false);

  const { data, isLoading } = useQuery<Settings>({
    queryKey: ["admin-settings"],
    queryFn: async () => {
      const { data } = await api.get("/admin/settings");
      return mergeDefaults(data.data);
    },
  });

  const saved = data ?? DEFAULTS;
  const form = draft ?? saved;

  const saveMut = useMutation({
    mutationFn: (settings: Settings) => api.put("/admin/settings", { settings }),
    onSuccess: () => {
      toast.success("Pengaturan platform, paket koin, dan paket Author Pro berhasil disimpan & langsung tampil di aplikasi user!");
      setDraft(null);
      setConfirmMaint(false);
      qc.invalidateQueries({ queryKey: ["admin-settings"] });
    },
    onError: (err) => {
      toast.error(apiErrorMessage(err, "Failed to save settings"));
      setConfirmMaint(false);
    },
  });

  const setNum = (key: keyof Settings, val: string) => {
    const n = parseFloat(val);
    setDraft((prev) => ({ ...(prev ?? saved), [key]: isNaN(n) ? 0 : n }));
  };

  const isDirty = draft !== null && JSON.stringify(draft) !== JSON.stringify(saved);

  const validationError = (() => {
    for (const domains of [form.external_trusted_domains, form.external_blocked_domains, form.external_shortener_domains]) {
      const error = externalDomainListError(domains);
      if (error) return error;
    }
    if (form.coin_to_idr_rate <= 0) return "Exchange rate must be greater than 0.";
    if (form.min_withdrawal_idr < 0) return "Minimum withdrawal cannot be negative.";
    if (form.platform_fee_percent < 0 || form.platform_fee_percent > 100)
      return "Platform fee must be between 0% and 100%.";
    if (form.max_tips_per_day < 1) return "Max tips per day must be at least 1.";
    if (form.max_image_mb < 1 || form.max_image_mb > 50)
      return "Max image size must be between 1 and 50 MB.";
    if (form.max_audio_mb < 1 || form.max_audio_mb > 100)
      return "Max audio size must be between 1 and 100 MB.";
    if (form.image_max_edge < 600 || form.image_max_edge > 6000)
      return "Image max dimension must be between 600 and 6000 px.";
    if (form.image_jpeg_quality < 60 || form.image_jpeg_quality > 100)
      return "JPEG quality must be between 60 and 100.";
    if (form.audio_max_seconds < 10 || form.audio_max_seconds > 3600)
      return "Max audio duration must be between 10 and 3600 seconds.";
    if (form.audio_bitrate_kbps < 32 || form.audio_bitrate_kbps > 320)
      return "Audio bitrate must be between 32 and 320 kbps.";
    for (const pkg of form.coin_packages) {
      if (!pkg.id.trim() || !pkg.name.trim()) return "Setiap paket koin wajib memiliki ID dan Nama.";
      if (pkg.coins < 1 || pkg.bonus < 0 || pkg.price_idr < 1000)
        return `Paket koin "${pkg.name}": koin minimal 1, bonus >= 0, dan harga minimal Rp 1.000.`;
    }
    for (const pkg of form.author_pro_packages) {
      if (!pkg.id.trim() || !pkg.name.trim()) return "Setiap paket Author Pro wajib memiliki ID dan Nama.";
      if (pkg.duration_days < 1 || pkg.price_idr < 1000)
        return `Paket Author Pro "${pkg.name}": durasi minimal 1 hari dan harga minimal Rp 1.000.`;
    }
    return null;
  })();

  const updateCoinPkg = (idx: number, patch: Partial<CoinPackage>) => {
    setDraft((prev) => {
      const base = prev ?? saved;
      const next = base.coin_packages.map((p, i) => (i === idx ? { ...p, ...patch } : p));
      return { ...base, coin_packages: next };
    });
  };

  const addCoinPkg = () => {
    setDraft((prev) => {
      const base = prev ?? saved;
      const nextId = `pkg_custom_${Date.now().toString().slice(-4)}`;
      return {
        ...base,
        coin_packages: [
          ...base.coin_packages,
          { id: nextId, name: "Custom Pack", coins: 200, bonus: 20, price_idr: 30000 },
        ],
      };
    });
  };

  const removeCoinPkg = (idx: number) => {
    setDraft((prev) => {
      const base = prev ?? saved;
      if (base.coin_packages.length <= 1) return base;
      return {
        ...base,
        coin_packages: base.coin_packages.filter((_, i) => i !== idx),
      };
    });
  };

  const updateProPkg = (idx: number, patch: Partial<AuthorProPackage>) => {
    setDraft((prev) => {
      const base = prev ?? saved;
      const next = base.author_pro_packages.map((p, i) => {
        if (i !== idx) return p;
        const updated = { ...p, ...patch };
        if (updated.is_lifetime) {
          updated.duration_days = 36500;
          updated.monthly_equivalent_idr = 0;
        } else if (updated.duration_days > 0) {
          updated.monthly_equivalent_idr = Math.round((updated.price_idr * 30) / updated.duration_days);
        }
        return updated;
      });
      return { ...base, author_pro_packages: next };
    });
  };

  const addProPkg = (isLifetime = false) => {
    setDraft((prev) => {
      const base = prev ?? saved;
      const nextId = isLifetime ? "pro_lifetime" : `pro_custom_${Date.now().toString().slice(-4)}`;
      return {
        ...base,
        author_pro_packages: [
          ...base.author_pro_packages,
          isLifetime
            ? {
                id: nextId,
                name: "Author Pro Lifetime (Selamanya)",
                duration_days: 36500,
                price_idr: 499000,
                monthly_equivalent_idr: 0,
                badge: "LIFETIME • SEKALI BAYAR SELAMANYA",
                is_lifetime: true,
              }
            : {
                id: nextId,
                name: "Author Pro 6 Bulan",
                duration_days: 180,
                price_idr: 139000,
                monthly_equivalent_idr: 23166,
                badge: "Custom Promo",
                is_lifetime: false,
              },
        ],
      };
    });
  };

  const removeProPkg = (idx: number) => {
    setDraft((prev) => {
      const base = prev ?? saved;
      if (base.author_pro_packages.length <= 1) return base;
      return {
        ...base,
        author_pro_packages: base.author_pro_packages.filter((_, i) => i !== idx),
      };
    });
  };

  const handleSave = () => {
    if (validationError) {
      toast.error(validationError);
      return;
    }
    if (form.maintenance_mode && !saved.maintenance_mode) {
      setConfirmMaint(true);
      return;
    }
    saveMut.mutate(form);
  };

  if (isLoading) {
    return (
      <div className="space-y-4 max-w-4xl">
        <Skeleton className="h-8 w-48" />
        <Skeleton className="h-64 w-full rounded-xl" />
      </div>
    );
  }

  return (
    <div className="space-y-6 max-w-4xl">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold">Platform Settings & Pricing</h1>
          <p className="text-xs text-muted-foreground mt-0.5">
            Atur paket koin custom, harga Author Pro (termasuk Lifetime), bagi hasil, dan kompresi media. Semua perubahan langsung tampil di aplikasi user.
          </p>
        </div>
        {isDirty && (
          <Button
            variant="ghost"
            size="sm"
            className="gap-1.5 text-muted-foreground"
            onClick={() => setDraft(null)}
            disabled={saveMut.isPending}
          >
            <RotateCcw size={13} /> Discard changes
          </Button>
        )}
      </div>

      <AIStudioSettingsPanel />
      {/* Custom Author Pro Packages (Including Lifetime) */}
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <CardTitle className="text-base flex items-center gap-2">
                <Sparkles size={16} className="text-amber-500" />
                Paket Langganan Author Pro (Bulanan, Tahunan & Lifetime)
              </CardTitle>
              <CardDescription>
                Ubah harga Rupiah, durasi hari, label badge, atau tambahkan paket Lifetime / Custom. Langsung tampil di halaman Author Pro aplikasi.
              </CardDescription>
            </div>
            <div className="flex gap-2">
              <Button size="sm" variant="outline" className="gap-1 text-xs" onClick={() => addProPkg(false)}>
                <Plus size={13} /> Tambah Paket Pro
              </Button>
              {!form.author_pro_packages.some((p) => p.is_lifetime || p.duration_days >= 3650) && (
                <Button
                  size="sm"
                  variant="outline"
                  className="gap-1 text-xs text-amber-600 border-amber-500/40"
                  onClick={() => addProPkg(true)}
                >
                  <Sparkles size={13} /> + Paket Lifetime
                </Button>
              )}
            </div>
          </div>
        </CardHeader>
        <CardContent className="space-y-3">
          {(() => {
            const basePkg =
              form.author_pro_packages.find((p) => !p.is_lifetime && p.duration_days <= 31) ??
              form.author_pro_packages.find((p) => !p.is_lifetime && p.duration_days > 0);
            const baseMonthly = basePkg && basePkg.duration_days > 0
              ? Math.round((basePkg.price_idr * 30) / basePkg.duration_days)
              : 0;
            return form.author_pro_packages.map((pkg, idx) => {
            const isLife = pkg.is_lifetime || pkg.duration_days >= 3650;
            const monthlyEq =
              !isLife && pkg.duration_days > 0
                ? Math.round((pkg.price_idr * 30) / pkg.duration_days)
                : 0;
            const savingsPct =
              !isLife && baseMonthly > 0 && monthlyEq > 0 && monthlyEq < baseMonthly
                ? Math.round(((baseMonthly - monthlyEq) / baseMonthly) * 100)
                : 0;
            const suggestedBadge =
              savingsPct >= 20
                ? `PALING HEMAT (${savingsPct}%)`
                : savingsPct > 0
                ? `Hemat ${savingsPct}%`
                : "Fleksibel";
            return (
              <div
                key={idx}
                className={`rounded-xl border p-3.5 space-y-3 ${
                  isLife ? "border-amber-500/40 bg-amber-500/5" : "bg-muted/20"
                }`}
              >
                <div className="flex items-center justify-between flex-wrap gap-2">
                  <div className="flex items-center gap-2 flex-wrap">
                    <Badge variant={isLife ? "default" : "secondary"} className="font-mono text-xs">
                      {pkg.id}
                    </Badge>
                    {isLife ? (
                      <Badge className="bg-amber-500 text-white text-[10px]">
                        LIFETIME (SELAMANYA)
                      </Badge>
                    ) : (
                      <span className="text-xs text-muted-foreground">
                        Setara{" "}
                        <strong className="text-foreground">
                          Rp {monthlyEq.toLocaleString("id-ID")}/bln
                        </strong>
                        {savingsPct > 0 ? ` • Hemat ${savingsPct}% vs bulanan` : ""}
                      </span>
                    )}
                  </div>
                  <div className="flex items-center gap-2">
                    <Button
                      type="button"
                      size="sm"
                      variant={isLife ? "default" : "outline"}
                      className="h-7 text-xs"
                      onClick={() =>
                        updateProPkg(idx, {
                          is_lifetime: !isLife,
                          duration_days: !isLife ? 36500 : 30,
                          badge: !isLife ? "LIFETIME • SEKALI BAYAR SELAMANYA" : pkg.badge,
                        })
                      }
                    >
                      {isLife ? "Mode: Lifetime" : "Jadikan Lifetime"}
                    </Button>
                    {form.author_pro_packages.length > 1 && (
                      <Button
                        type="button"
                        size="sm"
                        variant="ghost"
                        className="h-7 px-2 text-destructive hover:bg-destructive/10"
                        onClick={() => removeProPkg(idx)}
                      >
                        <Trash2 size={13} />
                      </Button>
                    )}
                  </div>
                </div>

                <div className="grid gap-3 sm:grid-cols-4">
                  <div className="space-y-1 sm:col-span-2">
                    <Label className="text-xs">Nama Paket</Label>
                    <Input
                      value={pkg.name}
                      onChange={(e) => updateProPkg(idx, { name: e.target.value })}
                      placeholder="Author Pro 1 Bulan"
                    />
                  </div>
                  <div className="space-y-1">
                    <Label className="text-xs">Harga (Rp)</Label>
                    <Input
                      type="number"
                      min={1000}
                      step={1000}
                      value={pkg.price_idr}
                      onChange={(e) =>
                        updateProPkg(idx, { price_idr: parseInt(e.target.value || "0", 10) || 0 })
                      }
                    />
                  </div>
                  <div className="space-y-1">
                    <Label className="text-xs">Durasi (Hari)</Label>
                    <Input
                      type="number"
                      min={1}
                      max={36500}
                      disabled={isLife}
                      value={pkg.duration_days}
                      onChange={(e) =>
                        updateProPkg(idx, {
                          duration_days: parseInt(e.target.value || "30", 10) || 30,
                        })
                      }
                    />
                  </div>
                </div>

                <div className="grid gap-3 sm:grid-cols-2">
                  <div className="space-y-1">
                    <Label className="text-xs">Kode ID Paket</Label>
                    <Input
                      value={pkg.id}
                      onChange={(e) => updateProPkg(idx, { id: e.target.value })}
                      placeholder="pro_1m"
                    />
                  </div>
                  <div className="space-y-1">
                    <div className="flex items-center justify-between">
                      <Label className="text-xs">Label Badge Promo</Label>
                      {!isLife && pkg.badge !== suggestedBadge && (
                        <button
                          type="button"
                          onClick={() => updateProPkg(idx, { badge: suggestedBadge })}
                          className="text-[11px] text-primary hover:underline cursor-pointer"
                        >
                          Pakai saran: {suggestedBadge}
                        </button>
                      )}
                    </div>
                    <Input
                      value={pkg.badge}
                      onChange={(e) => updateProPkg(idx, { badge: e.target.value })}
                      placeholder="PALING HEMAT"
                    />
                  </div>
                </div>
              </div>
            );
            });
          })()}
        </CardContent>
      </Card>

      {/* Custom Coin Top-Up Packages */}
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <CardTitle className="text-base flex items-center gap-2">
                <Coins size={16} className="text-amber-500" />
                Paket Top-Up Koin Pembaca (Custom Harga & Jumlah Koin)
              </CardTitle>
              <CardDescription>
                Atur harga Rupiah (berapa Rp) dapat berapa koin + bonus koin. Perubahan langsung tampil di layar Dompet / Top-Up aplikasi user.
              </CardDescription>
            </div>
            <Button size="sm" variant="outline" className="gap-1 text-xs" onClick={addCoinPkg}>
              <Plus size={13} /> Tambah Paket Koin
            </Button>
          </div>
        </CardHeader>
        <CardContent className="space-y-3">
          {form.coin_packages.map((pkg, idx) => (
            <div key={idx} className="rounded-xl border bg-muted/20 p-3.5 space-y-3">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <Badge variant="secondary" className="font-mono text-xs">
                    {pkg.id}
                  </Badge>
                  <span className="text-xs text-muted-foreground">
                    Total diterima user:{" "}
                    <strong className="text-foreground">
                      {(pkg.coins + pkg.bonus).toLocaleString()} Koin
                    </strong>{" "}
                    - Rp {pkg.price_idr.toLocaleString("id-ID")}
                    {pkg.coins + pkg.bonus > 0
                      ? ` (~Rp ${Math.round(pkg.price_idr / (pkg.coins + pkg.bonus)).toLocaleString("id-ID")}/koin)`
                      : ""}
                  </span>
                </div>
                {form.coin_packages.length > 1 && (
                  <Button
                    type="button"
                    size="sm"
                    variant="ghost"
                    className="h-7 px-2 text-destructive hover:bg-destructive/10"
                    onClick={() => removeCoinPkg(idx)}
                  >
                    <Trash2 size={13} />
                  </Button>
                )}
              </div>

              <div className="grid gap-3 sm:grid-cols-5">
                <div className="space-y-1">
                  <Label className="text-xs">ID Paket</Label>
                  <Input
                    value={pkg.id}
                    onChange={(e) => updateCoinPkg(idx, { id: e.target.value })}
                    placeholder="pkg_100"
                  />
                </div>
                <div className="space-y-1">
                  <Label className="text-xs">Nama Paket</Label>
                  <Input
                    value={pkg.name}
                    onChange={(e) => updateCoinPkg(idx, { name: e.target.value })}
                    placeholder="Starter Pack"
                  />
                </div>
                <div className="space-y-1">
                  <Label className="text-xs">Koin Utama</Label>
                  <Input
                    type="number"
                    min={1}
                    value={pkg.coins}
                    onChange={(e) =>
                      updateCoinPkg(idx, { coins: parseInt(e.target.value || "0", 10) || 0 })
                    }
                  />
                </div>
                <div className="space-y-1">
                  <Label className="text-xs">Bonus Koin</Label>
                  <Input
                    type="number"
                    min={0}
                    value={pkg.bonus}
                    onChange={(e) =>
                      updateCoinPkg(idx, { bonus: parseInt(e.target.value || "0", 10) || 0 })
                    }
                  />
                </div>
                <div className="space-y-1">
                  <Label className="text-xs">Harga (Rp)</Label>
                  <Input
                    type="number"
                    min={1000}
                    step={500}
                    value={pkg.price_idr}
                    onChange={(e) =>
                      updateCoinPkg(idx, { price_idr: parseInt(e.target.value || "0", 10) || 0 })
                    }
                  />
                </div>
              </div>
            </div>
          ))}
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Financial Rules</CardTitle>
          <CardDescription>Configure withdrawal thresholds, exchange rates, and platform fees.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-1.5">
              <Label>Coin to IDR Rate (Rp per coin)</Label>
              <Input
                type="number"
                min={1}
                value={form.coin_to_idr_rate}
                onChange={(e) => setNum("coin_to_idr_rate", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">
                1,000 coins = Rp {(form.coin_to_idr_rate * 1000).toLocaleString("id-ID")}
              </p>
            </div>
            <div className="space-y-1.5">
              <Label>Minimum Withdrawal (IDR)</Label>
              <Input
                type="number"
                min={0}
                step={5000}
                value={form.min_withdrawal_idr}
                onChange={(e) => setNum("min_withdrawal_idr", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">
                Rp {form.min_withdrawal_idr.toLocaleString("id-ID")} (
                {form.coin_to_idr_rate > 0
                  ? Math.ceil(form.min_withdrawal_idr / form.coin_to_idr_rate).toLocaleString()
                  : 0}{" "}
                coins)
              </p>
            </div>
          </div>

          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-1.5">
              <Label>Withdrawal Fee - Free Author (%)</Label>
              <Input
                type="number"
                min={0}
                max={100}
                value={form.platform_fee_percent}
                onChange={(e) => setNum("platform_fee_percent", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">
                Dipotong saat penarikan untuk author Free ({100 - form.platform_fee_percent}% diterima). Author Pro dikenakan 0%.
              </p>
            </div>

            <div className="space-y-1.5">
              <Label>Max Tips Per Day (per user)</Label>
              <Input
                type="number"
                min={1}
                value={form.max_tips_per_day}
                onChange={(e) => setNum("max_tips_per_day", e.target.value)}
              />
            </div>
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Media Upload & Compression (R2)</CardTitle>
          <CardDescription>
            Setiap gambar dan musik yang diunggah diperiksa tipe-nya dari byte (bukan ekstensi),
            dibatasi ukurannya, lalu dikompresi di server sebelum masuk ke Cloudflare R2.
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="flex items-center justify-between rounded-lg border p-3">
            <div>
              <p className="font-medium text-sm">Automatic Compression</p>
              <p className="text-xs text-muted-foreground">
                Perkecil gambar besar (Lanczos3 + JPEG progresif) & transcode audio ke M4A/AAC sebelum disimpan ke R2.
              </p>
            </div>
            <Button
              type="button"
              variant={form.media_compress ? "default" : "outline"}
              size="sm"
              onClick={() =>
                setDraft((prev) => {
                  const base = prev ?? saved;
                  return { ...base, media_compress: !base.media_compress };
                })
              }
            >
              {form.media_compress ? "Enabled" : "Disabled"}
            </Button>
          </div>

          <div className="grid gap-4 sm:grid-cols-3">
            <div className="space-y-1.5">
              <Label>Max Image Size (MB)</Label>
              <Input
                type="number"
                min={1}
                max={50}
                value={form.max_image_mb}
                onChange={(e) => setNum("max_image_mb", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">1–50 MB setelah kompresi</p>
            </div>
            <div className="space-y-1.5">
              <Label>Max Image Dimension (px)</Label>
              <Input
                type="number"
                min={600}
                max={6000}
                step={64}
                value={form.image_max_edge}
                onChange={(e) => setNum("image_max_edge", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">Sisi terpanjang (2048 px = tajam di layar 2K)</p>
            </div>
            <div className="space-y-1.5">
              <Label>JPEG Quality (60–100)</Label>
              <Input
                type="number"
                min={60}
                max={100}
                value={form.image_jpeg_quality}
                onChange={(e) => setNum("image_jpeg_quality", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">88 = tajam untuk teks visual AU Classic</p>
            </div>
          </div>

          <div className="grid gap-4 sm:grid-cols-3">
            <div className="space-y-1.5">
              <Label>Max Audio Size (MB)</Label>
              <Input
                type="number"
                min={1}
                max={100}
                value={form.max_audio_mb}
                onChange={(e) => setNum("max_audio_mb", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">1–100 MB per file musik</p>
            </div>
            <div className="space-y-1.5">
              <Label>Max Audio Duration (sec)</Label>
              <Input
                type="number"
                min={10}
                max={3600}
                step={30}
                value={form.audio_max_seconds}
                onChange={(e) => setNum("audio_max_seconds", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">
                {Math.round(form.audio_max_seconds / 60)} menit maks per episode
              </p>
            </div>
            <div className="space-y-1.5">
              <Label>Audio Bitrate (kbps)</Label>
              <Input
                type="number"
                min={32}
                max={320}
                step={16}
                value={form.audio_bitrate_kbps}
                onChange={(e) => setNum("audio_bitrate_kbps", e.target.value)}
              />
              <p className="text-xs text-muted-foreground">AAC transcode (128 kbps = jernih & hemat)</p>
            </div>
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Kebijakan tautan AU Modern</CardTitle>
          <CardDescription>Semua sumber baru tetap membutuhkan peninjauan manual, termasuk dari hosting populer. Domain dalam daftar juga berlaku untuk subdomainnya. Daftar blokir selalu didahulukan.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          {([
            ["external_trusted_domains", "Hosting yang dikenal", "Label hosting membantu pemeriksaan teknis dan tidak menyetujui isi secara otomatis."],
            ["external_blocked_domains", "Domain yang diblokir", "Pembaca tidak dapat memuat sumber dari domain ini, termasuk sumber yang sebelumnya disetujui."],
            ["external_shortener_domains", "Pemendek tautan yang ditolak", "Tolak URL pendek agar tujuan sumber tetap dapat diperiksa dengan jelas."],
          ] as const).map(([key, title, description]) => <div className="space-y-1.5" key={key}>
            <Label htmlFor={key}>{title}</Label>
            <textarea id={key} className="min-h-28 w-full rounded-md border bg-background p-3 font-mono text-sm" value={form[key].join("\n")}
              onChange={(event) => setDraft((previous) => ({ ...(previous ?? saved), [key]: event.target.value.split("\n") }))} />
            <p className="text-xs text-muted-foreground">{description} Satu domain per baris tanpa https:// atau wildcard.</p>
          </div>)}
          <label className="flex items-start gap-3 rounded-lg border p-3 text-sm">
            <input type="checkbox" className="mt-1 size-4" checked={form.external_allow_custom_domains}
              onChange={(event) => setDraft((previous) => ({ ...(previous ?? saved), external_allow_custom_domains: event.target.checked }))} />
            <span>Izinkan domain publik lain untuk diajukan<p className="mt-1 text-xs text-muted-foreground">Sumber tetap diperiksa dan harus disetujui sebelum terbit. Menonaktifkan opsi ini membatasi sumber ke daftar hosting yang dikenal.</p></span>
          </label>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">System</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="flex items-center justify-between">
            <div>
              <p className="font-medium text-sm">Maintenance Mode</p>
              <p className="text-xs text-muted-foreground">
                Block all non-admin API requests while maintenance is active
              </p>
            </div>
            <Button
              type="button"
              variant={form.maintenance_mode ? "destructive" : "outline"}
              size="sm"
              onClick={() =>
                setDraft((prev) => {
                  const base = prev ?? saved;
                  return { ...base, maintenance_mode: !base.maintenance_mode };
                })
              }
            >
              {form.maintenance_mode ? "Active (Click to Disable)" : "Inactive (Click to Enable)"}
            </Button>
          </div>
        </CardContent>
      </Card>

      {validationError && (
        <p className="text-xs text-destructive">{validationError}</p>
      )}

      <Button
        onClick={handleSave}
        disabled={saveMut.isPending || !isDirty || !!validationError}
        className="gap-2"
      >
        <Save size={15} /> {saveMut.isPending ? "Saving..." : "Save All Settings & Packages"}
      </Button>

      <ConfirmDialog
        open={confirmMaint}
        onOpenChange={(o) => {
          if (!o && !saveMut.isPending) setConfirmMaint(false);
        }}
        title="Enable Maintenance Mode?"
        description="All reader and author API requests will be blocked until you disable Maintenance Mode. Admin access stays open."
        confirmLabel="Yes, enable maintenance"
        destructive
        isPending={saveMut.isPending}
        onConfirm={() => saveMut.mutate(form)}
      />
    </div>
  );
}
