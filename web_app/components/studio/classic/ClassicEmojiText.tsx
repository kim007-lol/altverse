"use client";

import React from "react";
import {
  tokenizeEmojiSegments,
  type ClassicEmojiStyle,
} from "@/lib/classic-emoji";

export interface ClassicEmojiTextProps {
  text: string;
  emojiStyle?: ClassicEmojiStyle;
}

export const ClassicEmojiText: React.FC<ClassicEmojiTextProps> = ({
  text,
  emojiStyle = "native",
}) => {
  if (!text) return null;
  if (emojiStyle !== "ios") {
    return <>{text}</>;
  }
  const segments = tokenizeEmojiSegments(text, emojiStyle);
  return (
    <>
      {segments.map((seg, idx) =>
        seg.type === "emoji" ? (
          <img
            key={idx}
            src={seg.src}
            alt={seg.value}
            draggable={false}
            className="inline-block h-[1.18em] w-[1.18em] align-[-0.18em]"
          />
        ) : (
          <React.Fragment key={idx}>{seg.value}</React.Fragment>
        ),
      )}
    </>
  );
};
