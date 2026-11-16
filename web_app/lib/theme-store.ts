"use client";

import { create } from "zustand";

export type ThemePresetId = "inkPaper" | "midnightInk" | "popPanel";
export type ThemeBrightness = "light" | "dark";

export interface ThemePresetMeta {
  id: ThemePresetId;
  label: string;
  tagline: string;
  description: string;
  defaultBrightness: ThemeBrightness;
}

export const THEME_PRESETS: ThemePresetMeta[] = [
  {
    id: "popPanel",
    label: "Beige Pop Editorial",
    tagline: "Hangat, tegas & Gen-Z friendly",
    description:
      "Palet Linen Cream (#FAF0E6), Warm Bisque (#FFF0DB), dan Latte (#D9B99B) dengan garis Neo-Brutalist proporsional.",
    defaultBrightness: "light",
  },
  {
    id: "inkPaper",
    label: "Ink & Paper",
    tagline: "Klasik & sastra",
    description:
      "Kertas buku krem tua, aksen terakota, dan tipografi serif editorial seperti membaca novel cetak.",
    defaultBrightness: "light",
  },
  {
    id: "midnightInk",
    label: "Obsidian Espresso",
    tagline: "Gelap hangat & sinematik",
    description:
      "Hitam arang kopi pekat tanpa bias warna ungu, nyaman untuk maraton baca AU di malam hari.",
    defaultBrightness: "dark",
  },
];

export const PRESET_ACCENT_COLORS = [
  { name: "Latte Beige", hex: "#D9B99B" },
  { name: "Caramel Roast", hex: "#9E673B" },
  { name: "Terracotta", hex: "#C2410C" },
  { name: "Amber Gold", hex: "#D97706" },
  { name: "Forest Green", hex: "#15803D" },
  { name: "Teal Ink", hex: "#0F766E" },
  { name: "Ocean Blue", hex: "#2563EB" },
  { name: "Crimson Rose", hex: "#E11D48" },
  { name: "Hot Pink", hex: "#DB2777" },
  { name: "Purple", hex: "#8B5CF6" },
];

export interface ThemeTokens {
  background: string;
  surface: string;
  surfaceAlt: string;
  textPrimary: string;
  textSecondary: string;
  border: string;
  accent: string;
  accentSecondary: string;
  danger: string;
  readerBackground: string;
  chromeBackground: string;
  chromeForeground: string;
  cardRadius: string;
  controlRadius: string;
  borderWidth: string;
  fontDisplay: string;
  isDark: boolean;
}

const TOKEN_TABLE: Record<
  ThemePresetId,
  Record<ThemeBrightness, ThemeTokens>
> = {
  popPanel: {
    light: {
      background: "#FAF0E6",
      surface: "#FFF0DB",
      surfaceAlt: "#EED9C4",
      textPrimary: "#1D1611",
      textSecondary: "#6B5A4C",
      border: "#C9B699",
      accent: "#9E673B",
      accentSecondary: "#D9B99B",
      danger: "#B91C1C",
      readerBackground: "#FAF0E6",
      chromeBackground: "#FFF0DB",
      chromeForeground: "#1D1611",
      cardRadius: "12px",
      controlRadius: "8px",
      borderWidth: "1.5px",
      fontDisplay:
        "'Bricolage Grotesque', 'Plus Jakarta Sans', system-ui, sans-serif",
      isDark: false,
    },
    dark: {
      background: "#13100D",
      surface: "#1C1713",
      surfaceAlt: "#27201B",
      textPrimary: "#FAF0E6",
      textSecondary: "#C2B29F",
      border: "#3D3229",
      accent: "#B87E4F",
      accentSecondary: "#D9B99B",
      danger: "#F87171",
      readerBackground: "#100D0B",
      chromeBackground: "#1C1713",
      chromeForeground: "#FAF0E6",
      cardRadius: "12px",
      controlRadius: "8px",
      borderWidth: "1.5px",
      fontDisplay:
        "'Bricolage Grotesque', 'Plus Jakarta Sans', system-ui, sans-serif",
      isDark: true,
    },
  },
  inkPaper: {
    light: {
      background: "#FAF0E6",
      surface: "#FFF8EE",
      surfaceAlt: "#EED9C4",
      textPrimary: "#1B1712",
      textSecondary: "#685B4E",
      border: "#D8C6AC",
      accent: "#B45309",
      accentSecondary: "#D9B99B",
      danger: "#B91C1C",
      readerBackground: "#FAF0E6",
      chromeBackground: "#FFF0DB",
      chromeForeground: "#1B1712",
      cardRadius: "10px",
      controlRadius: "8px",
      borderWidth: "1px",
      fontDisplay: "'Fraunces', Georgia, 'Times New Roman', serif",
      isDark: false,
    },
    dark: {
      background: "#14110D",
      surface: "#1E1913",
      surfaceAlt: "#2A231B",
      textPrimary: "#FAF0E6",
      textSecondary: "#B8AC9A",
      border: "#3B3328",
      accent: "#D99B66",
      accentSecondary: "#D9B99B",
      danger: "#F87171",
      readerBackground: "#0F0C08",
      chromeBackground: "#14110D",
      chromeForeground: "#FAF0E6",
      cardRadius: "10px",
      controlRadius: "8px",
      borderWidth: "1px",
      fontDisplay: "'Fraunces', Georgia, 'Times New Roman', serif",
      isDark: true,
    },
  },
  midnightInk: {
    light: {
      background: "#FAF0E6",
      surface: "#FFFFFF",
      surfaceAlt: "#EED9C4",
      textPrimary: "#181411",
      textSecondary: "#665A50",
      border: "#D5C3AA",
      accent: "#8C5830",
      accentSecondary: "#D9B99B",
      danger: "#DC2626",
      readerBackground: "#FAF0E6",
      chromeBackground: "#FFF0DB",
      chromeForeground: "#181411",
      cardRadius: "12px",
      controlRadius: "8px",
      borderWidth: "1.5px",
      fontDisplay: "'Space Grotesk', 'Plus Jakarta Sans', system-ui, sans-serif",
      isDark: false,
    },
    dark: {
      background: "#0E0C0A",
      surface: "#171411",
      surfaceAlt: "#221D19",
      textPrimary: "#FAF0E6",
      textSecondary: "#B5A695",
      border: "#362D25",
      accent: "#C68B59",
      accentSecondary: "#D9B99B",
      danger: "#F87171",
      readerBackground: "#0B0908",
      chromeBackground: "#171411",
      chromeForeground: "#FAF0E6",
      cardRadius: "12px",
      controlRadius: "8px",
      borderWidth: "1.5px",
      fontDisplay: "'Space Grotesk', 'Plus Jakarta Sans', system-ui, sans-serif",
      isDark: true,
    },
  },
};

interface ThemeState {
  preset: ThemePresetId;
  brightness: ThemeBrightness;
  customAccent: string | null;
  hydrated: boolean;
  tokens: ThemeTokens;
  getTokens: () => ThemeTokens;
  setPreset: (preset: ThemePresetId) => void;
  setBrightness: (brightness: ThemeBrightness) => void;
  toggleBrightness: () => void;
  setCustomAccent: (hex: string | null) => void;
  hydrate: () => void;
}

const BRAND_MIGRATION_KEY = "altverse_theme_beige_v2";

function resolveTokens(
  preset: ThemePresetId,
  brightness: ThemeBrightness,
  customAccent: string | null
): ThemeTokens {
  const base =
    TOKEN_TABLE[preset]?.[brightness] ?? TOKEN_TABLE.popPanel.light;
  if (customAccent) {
    return { ...base, accent: customAccent };
  }
  return base;
}

const initialTokens = resolveTokens("popPanel", "light", null);

export const useThemeStore = create<ThemeState>((set, get) => ({
  preset: "popPanel",
  brightness: "light",
  customAccent: null,
  hydrated: false,
  tokens: initialTokens,

  getTokens: () => get().tokens,

  setPreset: (preset) => {
    const meta = THEME_PRESETS.find((p) => p.id === preset);
    const nextBrightness = meta?.defaultBrightness ?? get().brightness;
    if (typeof window !== "undefined") {
      localStorage.setItem("altverse_theme_preset", preset);
      localStorage.setItem("altverse_theme_brightness", nextBrightness);
      localStorage.setItem(BRAND_MIGRATION_KEY, "1");
    }
    const nextTokens = resolveTokens(preset, nextBrightness, get().customAccent);
    set({ preset, brightness: nextBrightness, tokens: nextTokens });
  },

  setBrightness: (brightness) => {
    if (typeof window !== "undefined") {
      localStorage.setItem("altverse_theme_brightness", brightness);
      localStorage.setItem(BRAND_MIGRATION_KEY, "1");
    }
    const nextTokens = resolveTokens(get().preset, brightness, get().customAccent);
    set({ brightness, tokens: nextTokens });
  },

  toggleBrightness: () => {
    const next = get().brightness === "dark" ? "light" : "dark";
    get().setBrightness(next);
  },

  setCustomAccent: (hex) => {
    if (typeof window !== "undefined") {
      if (hex) localStorage.setItem("altverse_theme_accent", hex);
      else localStorage.removeItem("altverse_theme_accent");
      localStorage.setItem(BRAND_MIGRATION_KEY, "1");
    }
    const nextTokens = resolveTokens(get().preset, get().brightness, hex);
    set({ customAccent: hex, tokens: nextTokens });
  },

  hydrate: () => {
    if (typeof window === "undefined") return;
    const migrated = localStorage.getItem(BRAND_MIGRATION_KEY);
    if (!migrated) {
      localStorage.setItem(BRAND_MIGRATION_KEY, "1");
      localStorage.setItem("altverse_theme_preset", "popPanel");
      localStorage.setItem("altverse_theme_brightness", "light");
      localStorage.removeItem("altverse_theme_accent");
      set({
        preset: "popPanel",
        brightness: "light",
        customAccent: null,
        tokens: initialTokens,
        hydrated: true,
      });
      return;
    }

    const savedPreset = localStorage.getItem(
      "altverse_theme_preset"
    ) as ThemePresetId | null;
    const savedBrightness = localStorage.getItem(
      "altverse_theme_brightness"
    ) as ThemeBrightness | null;
    const savedAccent = localStorage.getItem("altverse_theme_accent");

    const validPreset =
      savedPreset && savedPreset in TOKEN_TABLE ? savedPreset : "popPanel";
    const validBrightness =
      savedBrightness === "light" || savedBrightness === "dark"
        ? savedBrightness
        : "light";
    const validAccent = savedAccent || null;

    set({
      preset: validPreset,
      brightness: validBrightness,
      customAccent: validAccent,
      tokens: resolveTokens(validPreset, validBrightness, validAccent),
      hydrated: true,
    });
  },
}));

export function useThemeTokens(): ThemeTokens {
  return useThemeStore((s) => s.tokens);
}
