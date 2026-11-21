import type { Metadata } from "next";
import Link from "next/link";
import { LegalPage } from "@/components/shared/legal-page";
import { AccountDeletionForm } from "@/components/shared/account-deletion-form";

export const metadata: Metadata = { title: "Hapus Akun dan Data Altverse" };

export default function DeleteAccountPage() {
  return (
    <LegalPage title="Hapus Akun dan Data Altverse">
      <section>
        <h2>Cara menghapus akun</h2>
        <p>Masuk ke akun yang ingin dihapus. Isi konfirmasi pada halaman ini, lalu pilih Hapus akun permanen. Di aplikasi Android, buka Profil, pilih Pengaturan, lalu pilih Hapus Akun &amp; Data.</p>
      </section>
      <section>
        <h2>Data setelah penghapusan</h2>
        <p>Akses akun dan sesi berakhir, kredensial tidak lagi berlaku, dan data identitas pada profil akun dianonimkan. Hubungan akun dengan layanan masuk dan perangkat notifikasi dicabut.</p>
        <p>Catatan transaksi yang diperlukan untuk audit dapat disimpan. Karya yang sudah diterbitkan dan percakapan publik dapat tetap tercatat tanpa profil akun aktif. Untuk bantuan mengenai data pribadi yang ada di dalam karya, hubungi alamat privasi di bawah.</p>
      </section>
      <AccountDeletionForm />
      <section>
        <h2>Bantuan</h2>
        <p>Jika tidak dapat masuk ke akun, hubungi <a href="mailto:privacy@altverse.web.id" className="underline break-all">privacy@altverse.web.id</a> dari email yang terkait dengan akunmu. Jangan kirim kata sandi melalui email.</p>
        <Link href="/privacy" className="underline">Kebijakan Privasi</Link>
      </section>
    </LegalPage>
  );
}
