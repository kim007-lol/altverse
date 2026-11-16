import React from "react";
import { Lock } from "lucide-react";
import {
  FaWhatsapp,
  FaInstagram,
  FaXTwitter,
  FaLine,
  FaComment,
  FaTiktok,
  FaYoutube,
  FaSpotify,
  FaDiscord,
  FaTelegram,
} from "react-icons/fa6";
import {
  IoCall,
  IoChatbubble,
  IoVideocam,
  IoImages,
  IoCamera,
  IoDocumentText,
  IoCompass,
  IoSettings,
  IoMusicalNotes,
  IoCloudOutline,
  IoCalendar,
  IoTime,
  IoMail,
  IoCard,
  IoBagHandle,
  IoApps,
  IoMap,
} from "react-icons/io5";

export interface AppIconProps {
  appKey: string;
  size?: number;
  badge?: number;
  locked?: boolean;
  className?: string;
  onClick?: () => void;
}

/**
 * Authentic vector app icons for Altverse AU Modern using standard open-source library icons (react-icons).
 * Crisp at any DPI, authentic brand colors, and iOS squircle standard styling.
 */
export function AppIcon({
  appKey,
  size = 56,
  badge = 0,
  locked = false,
  className = "",
  onClick,
}: AppIconProps) {
  const key = (appKey || "whatsapp").toLowerCase().trim();
  const radius = Math.round(size * 0.225); // iOS squircle standard (22.5%)

  const renderGlyph = () => {
    switch (key) {
      case "whatsapp":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#29D366] to-[#128C7E]">
            <FaWhatsapp
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.62, height: size * 0.62 }}
            />
          </div>
        );

      case "instagram":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-tr from-[#FFDC80] via-[#FD1D1D] to-[#833AB4]">
            <FaInstagram
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.58, height: size * 0.58 }}
            />
          </div>
        );

      case "x":
      case "twitter":
      case "social":
        return (
          <div className="w-full h-full flex items-center justify-center bg-black">
            <FaXTwitter
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      case "line":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#06C755]">
            <FaLine
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.58, height: size * 0.58 }}
            />
          </div>
        );

      case "kakao":
      case "kakaotalk":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#FEE500]">
            <FaComment
              className="text-[#3A1D1D] drop-shadow-sm"
              style={{ width: size * 0.52, height: size * 0.52 }}
            />
          </div>
        );

      case "tiktok":
        return (
          <div className="w-full h-full flex items-center justify-center bg-black">
            <FaTiktok
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.52, height: size * 0.52 }}
            />
          </div>
        );

      case "youtube":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#FF0000]">
            <FaYoutube
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "spotify":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#1DB954]">
            <FaSpotify
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.6, height: size * 0.6 }}
            />
          </div>
        );

      case "discord":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#5865F2]">
            <FaDiscord
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      case "telegram":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#229ED9]">
            <FaTelegram
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.6, height: size * 0.6 }}
            />
          </div>
        );

      case "imessage":
      case "messages":
      case "chat":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#34C759] to-[#30D158]">
            <IoChatbubble
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      case "phone":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#34C759] to-[#248A3D]">
            <IoCall
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.52, height: size * 0.52 }}
            />
          </div>
        );

      case "facetime":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#34C759] to-[#248A3D]">
            <IoVideocam
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      case "camera":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#636366] to-[#2C2C2E]">
            <IoCamera
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      case "photos":
      case "gallery":
        return (
          <div className="w-full h-full flex items-center justify-center bg-white">
            <IoImages
              className="text-[#FF2D55] drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "notes":
        return (
          <div className="w-full h-full flex items-center justify-center bg-[#FFF9E6]">
            <IoDocumentText
              className="text-[#FF9500] drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      case "safari":
      case "browser":
        return (
          <div className="w-full h-full flex items-center justify-center bg-white">
            <IoCompass
              className="text-[#0A84FF] drop-shadow-sm"
              style={{ width: size * 0.62, height: size * 0.62 }}
            />
          </div>
        );

      case "settings":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#8E8E93] to-[#636366]">
            <IoSettings
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "music":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#FC3C44] to-[#FA233B]">
            <IoMusicalNotes
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "weather":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#2FA8FF] to-[#1073E6]">
            <IoCloudOutline
              className="text-[#FFCC00] drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "calendar":
        return (
          <div className="w-full h-full flex items-center justify-center bg-white">
            <IoCalendar
              className="text-[#FF3B30] drop-shadow-sm"
              style={{ width: size * 0.58, height: size * 0.58 }}
            />
          </div>
        );

      case "clock":
        return (
          <div className="w-full h-full flex items-center justify-center bg-black">
            <IoTime
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "maps":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#34C759] to-[#1E9E43]">
            <IoMap
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.56, height: size * 0.56 }}
            />
          </div>
        );

      case "mail":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#0A84FF] to-[#007AFF]">
            <IoMail
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.52, height: size * 0.52 }}
            />
          </div>
        );

      case "wallet":
      case "bank":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-br from-[#0F172A] to-[#334155]">
            <IoCard
              className="text-[#38BDF8] drop-shadow-sm"
              style={{ width: size * 0.52, height: size * 0.52 }}
            />
          </div>
        );

      case "shopee":
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-b from-[#EE4D2D] to-[#FF5722]">
            <IoBagHandle
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.54, height: size * 0.54 }}
            />
          </div>
        );

      default:
        return (
          <div className="w-full h-full flex items-center justify-center bg-gradient-to-br from-indigo-500 to-indigo-700">
            <IoApps
              className="text-white drop-shadow-sm"
              style={{ width: size * 0.52, height: size * 0.52 }}
            />
          </div>
        );
    }
  };

  return (
    <div
      onClick={onClick}
      className={`relative inline-block select-none cursor-pointer transition-transform active:scale-95 ${className}`}
      style={{ width: size, height: size }}
    >
      {/* Squircle container with iOS standard rounded corners */}
      <div
        className="w-full h-full overflow-hidden shadow-md flex items-center justify-center"
        style={{ borderRadius: radius }}
      >
        {renderGlyph()}
      </div>

      {/* Lock overlay if app is disabled/locked in scene */}
      {locked && (
        <div
          className="absolute inset-0 bg-black/60 flex items-center justify-center backdrop-blur-xs"
          style={{ borderRadius: radius }}
        >
          <Lock className="w-5 h-5 text-white/90" />
        </div>
      )}

      {/* iOS standard unread badge */}
      {badge > 0 && (
        <div
          className="absolute -top-1 -right-1 min-w-[20px] h-5 px-1.5 rounded-full bg-[#FF3B30] text-white text-[10px] font-extrabold flex items-center justify-center border-2 border-white shadow-sm"
          style={{
            fontSize: Math.max(9, Math.round(size * 0.18)),
            minWidth: Math.round(size * 0.35),
            height: Math.round(size * 0.35),
          }}
        >
          {badge > 99 ? "99+" : badge}
        </div>
      )}
    </div>
  );
}

/**
 * Authentic WhatsApp doodle wallpaper SVG background.
 * Renders the real repeating pattern of subtle icons (tea mugs, speech balloons, gamepads, clocks).
 */
export function WhatsAppBackground({
  isDark = false,
  className = "",
  children,
}: {
  isDark?: boolean;
  className?: string;
  children?: React.ReactNode;
}) {
  const bgColor = isDark ? "#0B141A" : "#EFEAE2";
  const doodleColor = isDark ? "#FFFFFF" : "#000000";
  const opacity = isDark ? 0.045 : 0.055;

  return (
    <div
      className={`relative w-full h-full flex flex-col ${className}`}
      style={{ backgroundColor: bgColor }}
    >
      {/* Doodle overlay pattern */}
      <div
        className="absolute inset-0 pointer-events-none"
        style={{
          opacity,
          backgroundImage: `url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='140' height='140' viewBox='0 0 140 140'%3E%3Cpath fill='${encodeURIComponent(
            doodleColor
          )}' d='M15 15 a5 5 0 0 1 10 0 a5 5 0 0 1 -10 0 M55 20 l8 0 l0 8 l-8 0 z M85 15 c0-5 8-5 8 0 c0 5 -8 5 -8 0 M115 18 l6 10 l-12 0 z M25 55 c-5-5-5-12 0-15 c5 5 12 5 15 0 c5 5 5 12 0 15 c-5-5-12-5-15 0 M65 50 a6 6 0 1 0 12 0 a6 6 0 1 0 -12 0 M105 45 l14 0 l0 4 l-14 0 z M20 95 a8 8 0 0 0 16 0 a8 8 0 0 0 -16 0 M50 90 l12 12 l-8 2 z M90 85 c-4 0 -7 3 -7 7 c0 4 3 7 7 7 c4 0 7 -3 7 -7 c0 -4 -3 -7 -7 -7 M120 92 l6 -6 l6 6 l-6 6 z'/%3E%3C/svg%3E")`,
          backgroundRepeat: "repeat",
        }}
      />
      <div className="relative z-10 flex-1 flex flex-col">{children}</div>
    </div>
  );
}

/**
 * Authentic LINE chat wallpaper (pale steel-blue `#849EB0`).
 */
export function LineBackground({
  children,
  className = "",
}: {
  children?: React.ReactNode;
  className?: string;
}) {
  return (
    <div
      className={`relative w-full h-full flex flex-col bg-[#849EB0] ${className}`}
    >
      {children}
    </div>
  );
}

/**
 * Authentic KakaoTalk chat wallpaper (pastel sky blue `#B2C7D9`).
 */
export function KakaoBackground({
  children,
  className = "",
}: {
  children?: React.ReactNode;
  className?: string;
}) {
  return (
    <div
      className={`relative w-full h-full flex flex-col bg-[#B2C7D9] ${className}`}
    >
      {children}
    </div>
  );
}

/**
 * Authentic X/Twitter timeline background (pure black / dark border).
 */
export function XBackground({
  isDark = true,
  children,
  className = "",
}: {
  isDark?: boolean;
  children?: React.ReactNode;
  className?: string;
}) {
  const bg = isDark ? "#000000" : "#FFFFFF";
  const text = isDark ? "#FFFFFF" : "#0F1419";
  return (
    <div
      className={`relative w-full h-full flex flex-col ${className}`}
      style={{ backgroundColor: bg, color: text }}
    >
      {children}
    </div>
  );
}
