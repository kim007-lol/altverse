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
