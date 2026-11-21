import type { Metadata } from "next";
import Link from "next/link";
import { LegalPage } from "@/components/shared/legal-page";

export const metadata: Metadata = { title: "Syarat Layanan Altverse" };

export default function TermsPage() {
  return (
    <LegalPage title="Syarat Layanan Altverse">
      <section>
        <h2>Akun dan batas usia</h2>
        <p>Untuk membuat akun Altverse, kamu harus berusia minimal 13 tahun. Patuhi batas usia konten dan jaga keamanan kredensial akunmu.</p>
      </section>
      <section>
        <h2>Penggunaan layanan</h2>
        <p>Altverse menyediakan alat untuk membaca, menulis, dan berbagi cerita. Hormati pengguna lain, hak cipta, privasi, dan peraturan yang berlaku. Perjanjian pengguna menjelaskan aturan konten dan moderasi.</p>
      </section>
      <section>
        <h2>Bantuan dan penghapusan akun</h2>
        <p>Untuk meminta bantuan, hubungi <a href="mailto:support@altverse.web.id" className="underline break-all">support@altverse.web.id</a>. Kamu dapat mengajukan penghapusan dari Pengaturan atau halaman Hapus Akun.</p>
      </section>
      <nav aria-label="Dokumen layanan" className="flex flex-wrap gap-4 underline">
        <Link href="/eula">Perjanjian Pengguna (EULA)</Link>
        <Link href="/privacy">Kebijakan Privasi</Link>
        <Link href="/delete-account">Hapus Akun</Link>
      </nav>
    </LegalPage>
  );
}
