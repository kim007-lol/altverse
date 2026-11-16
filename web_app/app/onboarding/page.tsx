'use client';

import React, { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import {
  BookOpen,
  Wand2,
  Sparkles,
  Check,
  ArrowRight,
  Palette,
} from 'lucide-react';
import { toast } from 'sonner';
import { useAuthStore } from '@/lib/auth-store';
import { useThemeStore, THEME_PRESETS } from '@/lib/theme-store';
import { apiGet } from '@/lib/api-client';

export default function OnboardingPage() {
  const router = useRouter();
  const { user, activeMode, switchRole, setActiveMode } = useAuthStore();
  const { preset, setPreset, tokens } = useThemeStore();

  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [selectedRole, setSelectedRole] = useState<'reader' | 'author'>(
    activeMode,
  );
  const [genres, setGenres] = useState<any[]>([]);
  const [selectedGenres, setSelectedGenres] = useState<number[]>([]);
  const [isSaving, setIsSaving] = useState(false);

  useEffect(() => {
    apiGet('public/genres').then((res) => {
      if (res.success && Array.isArray(res.data)) {
        setGenres(res.data);
      }
    });
  }, []);

  const toggleGenre = (id: number) => {
    setSelectedGenres((prev) =>
      prev.includes(id) ? prev.filter((g) => g !== id) : [...prev, id],
    );
  };

  const handleFinish = async () => {
    setIsSaving(true);
    try {
      if (user && user.role !== selectedRole) {
        await switchRole(selectedRole);
      } else {
        setActiveMode(selectedRole);
      }
      if (typeof window !== 'undefined') {
        localStorage.setItem(
          'altverse_preferred_genres',
          JSON.stringify(selectedGenres),
        );
      }
      toast.success('Preferensi berhasil disimpan!');
      router.push(selectedRole === 'author' ? '/author/dashboard' : '/');
    } finally {
      setIsSaving(false);
    }
  };

  return (
    <div className="min-h-dvh flex items-center justify-center px-4 py-10">
      <div className="w-full max-w-2xl pop-card p-6 sm:p-8 space-y-6 shadow-xl">
        {/* Progress Indicator */}
        <div className="flex items-center justify-between text-xs font-bold">
          <span style={{ color: tokens.accent }}>Langkah {step} dari 3</span>
          <div className="flex gap-1.5">
            {[1, 2, 3].map((s) => (
              <div
                key={s}
                style={{
                  backgroundColor:
                    s <= step ? tokens.accent : tokens.surfaceAlt,
                }}
                className="w-8 h-2 rounded-full transition-all"
              />
            ))}
          </div>
        </div>

        {step === 1 && (
          <div className="space-y-5">
            <div>
              <h1 className="font-display text-2xl font-extrabold">
                Pilih Pengalaman Utamamu
              </h1>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs mt-1"
              >
                Kamu bisa berpindah antara Mode Reader dan Mode Author Studio
                kapan saja dengan 1 klik di navigasi.
              </p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <button
                type="button"
                onClick={() => setSelectedRole('reader')}
                style={{
                  borderColor:
                    selectedRole === 'reader' ? tokens.accent : tokens.border,
                  backgroundColor:
                    selectedRole === 'reader'
                      ? tokens.surfaceAlt
                      : tokens.surface,
                }}
                className="p-5 rounded-2xl border-2 text-left space-y-2 cursor-pointer transition"
              >
                <div
                  style={{ backgroundColor: tokens.accent }}
                  className="w-10 h-10 rounded-xl flex items-center justify-center text-white"
                >
                  <BookOpen className="w-5 h-5" />
                </div>
                <div className="font-display font-extrabold text-base">
                  Mode Reader
                </div>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  Jelajahi FYP, baca cerita AU Classic & interaktif (chat WA, X,
                  dan simulasi HP Modern), kumpulkan XP, badge, dan koleksi
                  favoritmu.
                </p>
              </button>

              <button
                type="button"
                onClick={() => setSelectedRole('author')}
                style={{
                  borderColor:
                    selectedRole === 'author' ? tokens.accent : tokens.border,
                  backgroundColor:
                    selectedRole === 'author'
                      ? tokens.surfaceAlt
                      : tokens.surface,
                }}
                className="p-5 rounded-2xl border-2 text-left space-y-2 cursor-pointer transition"
              >
                <div
                  style={{ backgroundColor: tokens.accent }}
                  className="w-10 h-10 rounded-xl flex items-center justify-center text-white"
                >
                  <Wand2 className="w-5 h-5" />
                </div>
                <div className="font-display font-extrabold text-base">
                  Mode Author Studio
                </div>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  Bangun karya di Classic AU Studio, Modern Phone Studio
                  (4-tab), atau Visual Page Editor, pantau analitik, dan tarik
                  pendapatan koin.
                </p>
              </button>
            </div>

            <div className="flex justify-end">
              <button
                onClick={() => setStep(2)}
                className="pop-btn-primary px-6 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
              >
                <span>Lanjut Pilih Genre</span>
                <ArrowRight className="w-4 h-4" />
              </button>
            </div>
          </div>
        )}

        {step === 2 && (
          <div className="space-y-5">
            <div>
              <h1 className="font-display text-2xl font-extrabold">
                Pilih Genre Favoritmu
              </h1>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs mt-1"
              >
                Rekomendasi FYP akan disesuaikan dengan genre pilihanmu.
              </p>
            </div>

            <div className="flex flex-wrap gap-2.5 max-h-64 overflow-y-auto py-1">
              {genres.map((g: any) => {
                const active = selectedGenres.includes(g.id);
                return (
                  <button
                    key={g.id}
                    type="button"
                    onClick={() => toggleGenre(g.id)}
                    style={{
                      backgroundColor: active
                        ? tokens.accent
                        : tokens.surfaceAlt,
                      color: active ? '#fff' : tokens.textPrimary,
                      borderColor: active ? tokens.accent : tokens.border,
                    }}
                    className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer transition"
                  >
                    {active && <Check className="w-3.5 h-3.5" />}
                    <span>{g.name}</span>
                  </button>
                );
              })}
            </div>

            <div className="flex justify-between">
              <button
                onClick={() => setStep(1)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-4 py-2.5 rounded-xl border text-xs font-bold cursor-pointer"
              >
                Kembali
              </button>
              <button
                onClick={() => setStep(3)}
                className="pop-btn-primary px-6 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
              >
                <span>Lanjut Pilih Tema Visual</span>
                <ArrowRight className="w-4 h-4" />
              </button>
            </div>
          </div>
        )}

        {step === 3 && (
          <div className="space-y-5">
            <div className="flex items-center gap-2">
              <Palette style={{ color: tokens.accent }} className="w-5 h-5" />
              <div>
                <h1 className="font-display text-2xl font-extrabold">
                  Pilih Karakter Visual (Tema)
                </h1>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  Sama persis dengan 3 preset ikonik aplikasi mobile Altverse.
                </p>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              {THEME_PRESETS.map((p) => {
                const active = preset === p.id;
                return (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => setPreset(p.id)}
                    style={{
                      borderColor: active ? tokens.accent : tokens.border,
                      backgroundColor: active
                        ? tokens.surfaceAlt
                        : tokens.surface,
                    }}
                    className="p-4 rounded-2xl border-2 text-left space-y-1.5 cursor-pointer transition"
                  >
                    <div className="text-xs font-extrabold flex items-center justify-between">
                      <span>{p.label}</span>
                      {active && (
                        <Check
                          style={{ color: tokens.accent }}
                          className="w-4 h-4"
                        />
                      )}
                    </div>
                    <div
                      style={{ color: tokens.accent }}
                      className="text-[11px] font-bold"
                    >
                      {p.tagline}
                    </div>
                    <p
                      style={{ color: tokens.textSecondary }}
                      className="text-[11px] leading-relaxed"
                    >
                      {p.description}
                    </p>
                  </button>
                );
              })}
            </div>

            <div className="flex justify-between pt-2">
              <button
                onClick={() => setStep(2)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-4 py-2.5 rounded-xl border text-xs font-bold cursor-pointer"
              >
                Kembali
              </button>
              <button
                onClick={handleFinish}
                disabled={isSaving}
                className="pop-btn-primary px-6 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
              >
                <Sparkles className="w-4 h-4" />
                <span>
                  {isSaving ? 'Menyimpan...' : 'Mulai Jelajahi Altverse'}
                </span>
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
