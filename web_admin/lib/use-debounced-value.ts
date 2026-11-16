import { useEffect, useState } from "react";

// useDebouncedValue menunda nilai yang berubah cepat (kolom pencarian admin)
// selama delayMs sebelum nilainya dipublikasikan. Input di layar tetap terasa
// instan karena tetap terikat ke state asli, sementara queryKey hanya berubah
// setelah admin berhenti mengetik - jadi tidak ada satu request per karakter.
export function useDebouncedValue<T>(value: T, delayMs = 300): T {
  const [debounced, setDebounced] = useState(value);

  useEffect(() => {
    const id = setTimeout(() => setDebounced(value), delayMs);
    return () => clearTimeout(id);
  }, [value, delayMs]);

  return debounced;
}
