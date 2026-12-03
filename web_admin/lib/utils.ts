import { clsx, type ClassValue } from "clsx"
import { twMerge } from "tailwind-merge"

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs))
}

// apiErrorMessage extracts the backend envelope message so admin toasts show
// actionable validation errors instead of a generic failure string. For 422s
// the backend puts field details in `errors` while `message` stays generic.
export function apiErrorMessage(err: unknown, fallback = "Something went wrong"): string {
  const response = (err as {
    response?: { data?: { message?: unknown; errors?: unknown } }
  })?.response
  const data = response?.data

  const errors = data?.errors
  if (errors && typeof errors === "object") {
    for (const [field, value] of Object.entries(errors as Record<string, unknown>)) {
      const first = Array.isArray(value) ? value.find((v) => typeof v === "string") : value
      if (typeof first === "string" && first.trim()) {
        return field === "message" ? first : `${field.replace(/_/g, " ")}: ${first}`
      }
    }
  }

  const message = data?.message
  return typeof message === "string" && message.trim() ? message : fallback
}

// resolveAdminMediaUrl normalizes cover/avatar paths (full URL, /images/..., r2://, or bare R2 keys).
export function resolveAdminMediaUrl(raw?: string | null): string | null {
  if (!raw) return null
  const trimmed = raw.trim()
  if (!trimmed) return null
  if (/^https?:\/\//i.test(trimmed) || trimmed.startsWith("data:")) {
    return trimmed
  }
  const r2Base = (process.env.NEXT_PUBLIC_R2_PUBLIC_URL || "").replace(/\/+$/, "")
  const apiBase = (process.env.NEXT_PUBLIC_API_URL || "http://127.0.0.1:8080/api/v1").replace(/\/+$/, "")
  if (trimmed.startsWith("r2://")) {
    const key = trimmed.slice(5).replace(/^\/+/, "")
    if (!key) return null
    return r2Base ? `${r2Base}/${key}` : `${apiBase}/images/${key}`
  }
  if (trimmed.startsWith("/")) {
    try {
      return new URL(trimmed, apiBase).toString()
    } catch {
      return trimmed
    }
  }
  return r2Base ? `${r2Base}/${trimmed}` : `${apiBase}/images/${trimmed}`
}
