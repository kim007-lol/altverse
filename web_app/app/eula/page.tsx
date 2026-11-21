import type { Metadata } from "next";
import Link from "next/link";
import { LegalPage } from "@/components/shared/legal-page";

export const metadata: Metadata = { title: "Perjanjian Pengguna Altverse" };

export default function EulaPage() {
  return (
    <LegalPage title="Perjanjian Pengguna Altverse (EULA)">
      <section>
        <h2>Konten yang boleh dibagikan</h2>
        <p>Bagikan karya, media, dan komentar yang kamu buat atau yang hak penggunaannya kamu miliki. Kamu memberi izin kepada Altverse untuk menyimpan, memproses, dan menampilkan konten sesuai pilihan penerbitanmu.</p>
      </section>
      <section>
        <h2>Perilaku dan konten yang dilarang</h2>
        <p>Altverse tidak menoleransi eksploitasi seksual anak, ancaman, pelecehan, ujaran kebencian, penyebaran data pribadi tanpa izin, penipuan, pelanggaran hak cipta, atau konten ilegal. Aturan ini berlaku untuk cerita, profil, gambar, dan komentar.</p>
      </section>
      <section>
        <h2>Pelaporan dan moderasi</h2>
        <p>Gunakan menu Laporkan pada konten atau profil. Moderator dapat meninjau laporan, menyembunyikan konten, atau membatasi hingga menonaktifkan akun yang melanggar. Hubungi <a href="mailto:support@altverse.web.id" className="underline break-all">support@altverse.web.id</a> jika kamu perlu bantuan.</p>
      </section>
      <nav aria-label="Dokumen layanan" className="flex flex-wrap gap-4 underline">
        <Link href="/terms">Syarat Layanan</Link>
        <Link href="/privacy">Kebijakan Privasi</Link>
      </nav>
    </LegalPage>
  );
}
