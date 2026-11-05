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
    id: "inkPaper",
    label: "Ink & Paper",
    tagline: "Hangat & editorial",
    description:
      "Kertas krem, aksen burnt orange, judul serif. Terasa seperti membaca tankobon.",
    defaultBrightness: "light",
  },
  {
    id: "midnightInk",
    label: "Midnight Ink",
    tagline: "Gelap & sinematik",
    description:
      "Hitam pekat, glass panel, neon ungu-cyan. Fokus penuh ke artwork.",
    defaultBrightness: "dark",
  },
  {
    id: "popPanel",
    label: "Pop Panel",
    tagline: "Pop & berani",
    description:
      "Kuning komik, outline tebal, judul super bold. Energi seperti cover manga.",
    defaultBrightness: "light",
  },
];

export const PRESET_ACCENT_COLORS = [
  { name: "Purple", hex: "#C084FC" },
  { name: "Blue", hex: "#3B82F6" },
  { name: "Pink", hex: "#EC4899" },
  { name: "Orange", hex: "#F97316" },
  { name: "Green", hex: "#22C55E" },
  { name: "Teal", hex: "#14B8A6" },
  { name: "Red", hex: "#EF4444" },
  { name: "Indigo", hex: "#6366F1" },
  { name: "Amber", hex: "#F59E0B" },
  { name: "Rose", hex: "#F43F5E" },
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
  inkPaper: {
    light: {
      background: "#F4EDDF",
      surface: "#FBF6EC",
      surfaceAlt: "#EDE3D2",
      textPrimary: "#1B1712",
      textSecondary: "#6F675C",
      border: "#DED3C1",
      accent: "#C2410C",
      accentSecondary: "#0F766E",
      danger: "#B91C1C",
      readerBackground: "#EFE7D8",
      chromeBackground: "#F4EDDF",
      chromeForeground: "#1B1712",
      cardRadius: "14px",
      controlRadius: "12px",
      borderWidth: "1px",
      fontDisplay: "Georgia, 'Times New Roman', serif",
      isDark: false,
    },
    dark: {
      background: "#14110D",
      surface: "#1E1913",
      surfaceAlt: "#2A231B",
      textPrimary: "#F5EEE1",
      textSecondary: "#B8AC9A",
      border: "#3B3328",
      accent: "#E86B4A",
      accentSecondary: "#5EEAD4",
      danger: "#F87171",
      readerBackground: "#0F0C08",
      chromeBackground: "#14110D",
      chromeForeground: "#F5EEE1",
      cardRadius: "14px",
      controlRadius: "12px",
      borderWidth: "1px",
      fontDisplay: "Georgia, 'Times New Roman', serif",
      isDark: true,
    },
  },
  midnightInk: {
    light: {
      background: "#F6F6FB",
      surface: "#FFFFFF",
      surfaceAlt: "#EDEDF6",
      textPrimary: "#0D0D14",
      textSecondary: "#6B6B7B",
      border: "#E1E1EC",
      accent: "#7C3AED",
      accentSecondary: "#0891B2",
      danger: "#DC2626",
      readerBackground: "#EDEDF5",
      chromeBackground: "#F6F6FB",
      chromeForeground: "#0D0D14",
      cardRadius: "18px",
      controlRadius: "14px",
      borderWidth: "1px",
      fontDisplay: "'Space Grotesk', system-ui, sans-serif",
      isDark: false,
    },
    dark: {
      background: "#07070A",
      surface: "#121218",
      surfaceAlt: "#1A1A23",
      textPrimary: "#F2F1F7",
      textSecondary: "#A5A3B3",
      border: "#2A2A35",
      accent: "#A78BFA",
      accentSecondary: "#67E8F9",
      danger: "#F87171",
      readerBackground: "#050507",
      chromeBackground: "#07070A",
      chromeForeground: "#F2F1F7",
      cardRadius: "18px",
      controlRadius: "14px",
      borderWidth: "1px",
      fontDisplay: "'Space Grotesk', system-ui, sans-serif",
      isDark: true,
    },
  },
  popPanel: {
    light: {
      background: "#FAF9F6",
      surface: "#FFFFFF",
      surfaceAlt: "#F4F2F9",
      textPrimary: "#18181B",
      textSecondary: "#71717A",
      border: "#E4E4E7",
      accent: "#8B5CF6",
      accentSecondary: "#FBBF24",
      danger: "#DC2626",
      readerBackground: "#FAF9F6",
      chromeBackground: "#FFFFFF",
      chromeForeground: "#18181B",
      cardRadius: "16px",
      controlRadius: "12px",
      borderWidth: "1.5px",
      fontDisplay: "'Plus Jakarta Sans', system-ui, sans-serif",
      isDark: false,
    },
    dark: {
      background: "#0F0E14",
      surface: "#181720",
      surfaceAlt: "#23212E",
      textPrimary: "#F8FAFC",
      textSecondary: "#94A3B8",
      border: "#2E2C3D",
      accent: "#A78BFA",
      accentSecondary: "#FBBF24",
      danger: "#F87171",
      readerBackground: "#0F0E14",
      chromeBackground: "#181720",
      chromeForeground: "#F8FAFC",
      cardRadius: "16px",
      controlRadius: "12px",
      borderWidth: "1.5px",
      fontDisplay: "'Plus Jakarta Sans', system-ui, sans-serif",
      isDark: true,
    },
  },
};

interface ThemeState {
  preset: ThemePresetId;
  brightness: ThemeBrightness;
  customAccent: string | null;
  hydrated: boolean;
  getTokens: () => ThemeTokens;
  setPreset: (preset: ThemePresetId) => void;
  setBrightness: (brightness: ThemeBrightness) => void;
  toggleBrightness: () => void;
  setCustomAccent: (hex: string | null) => void;
  hydrate: () => void;
}

export const useThemeStore = create<ThemeState>((set, get) => ({
  preset: "popPanel",
  brightness: "dark",
  customAccent: null,
  hydrated: false,

  getTokens: () => {
    const { preset, brightness, customAccent } = get();
    const base =
      TOKEN_TABLE[preset]?.[brightness] ?? TOKEN_TABLE.popPanel.dark;
    if (customAccent) {
      return { ...base, accent: customAccent };
    }
    return base;
  },

  setPreset: (preset) => {
    const meta = THEME_PRESETS.find((p) => p.id === preset);
    const nextBrightness = meta?.defaultBrightness ?? get().brightness;
    if (typeof window !== "undefined") {
      localStorage.setItem("altverse_theme_preset", preset);
      localStorage.setItem("altverse_theme_brightness", nextBrightness);
    }
    set({ preset, brightness: nextBrightness });
  },

  setBrightness: (brightness) => {
    if (typeof window !== "undefined") {
      localStorage.setItem("altverse_theme_brightness", brightness);
    }
    set({ brightness });
  },

  toggleBrightness: () => {
    const next = get().brightness === "dark" ? "light" : "dark";
    get().setBrightness(next);
  },

  setCustomAccent: (hex) => {
    if (typeof window !== "undefined") {
      if (hex) localStorage.setItem("altverse_theme_accent", hex);
      else localStorage.removeItem("altverse_theme_accent");
    }
    set({ customAccent: hex });
  },

  hydrate: () => {
    if (typeof window === "undefined") return;
    const savedPreset = localStorage.getItem(
      "altverse_theme_preset"
    ) as ThemePresetId | null;
    const savedBrightness = localStorage.getItem(
      "altverse_theme_brightness"
    ) as ThemeBrightness | null;
    const savedAccent = localStorage.getItem("altverse_theme_accent");

    set({
      preset:
        savedPreset && savedPreset in TOKEN_TABLE ? savedPreset : "popPanel",
      brightness:
        savedBrightness === "light" || savedBrightness === "dark"
          ? savedBrightness
          : "dark",
      customAccent: savedAccent || null,
      hydrated: true,
    });
  },
}));

