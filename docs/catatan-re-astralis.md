# Catatan belajar reverse engineering di Astralis

## 01 · Apakah RE cukup sekali? Apa hubungannya dengan Asterism?

**Jawaban singkat:** hasil RE bisa dipakai berkali-kali. Kita kembali menyelidiki
client kalau ada pertanyaan yang belum terjawab, misalnya saat fitur baru muncul
atau hasil di layar berbeda dari yang kita harapkan.

### Langkah 1 — Kenali peran masing-masing

Bayangkan kamu menekan tombol **Quick Tier-Up** untuk menaikkan karakter.

- **Client** adalah game Stella Sora di PC kamu. Ia menampilkan tombol, mengirim
  permintaan, lalu menampilkan hasil.
- **Asterism** adalah patch untuk client. Salah satu tugasnya mengarahkan koneksi
  game ke Astralis. Kode Asterism bisa kita baca untuk memahami perubahan di
  sisi client.
- **Astralis** adalah server yang menerima permintaan, menghitung biaya dan
  level baru, menyimpan perubahan, lalu mengirim jawaban.

**Reverse engineering (RE)** adalah cara menyelidiki bagaimana sesuatu bekerja
dari petunjuk yang tersedia. Untuk memahami Quick Tier-Up, pertanyaannya:
*apa yang dikirim game, dan jawaban apa yang dibutuhkan agar layar menampilkan
hasil yang benar?* Kode Asterism saja tidak menjawab pertanyaan itu.

### Langkah 2 — Ikuti satu kasus nyata

Pada Stella Sora versi `2.0.0.154`, karakter sempat terlihat **level 0**
setelah Quick Tier-Up. Saat login ulang, level sebelumnya muncul lagi.

1. **Amati perilaku.** Server menerima permintaan dan menjawab “sukses”,
   tetapi jawabannya kosong. Koneksi sudah berfungsi.
2. **Pelajari pesan.** Dari definisi pesan di client, kita tahu permintaan
   berisi ID karakter dan daftar item EXP. Ternyata game tidak menyebut
   target tier secara langsung.
3. **Simpulkan aturan.** Dengan melihat level awal, item EXP, dan tabel
   kenaikan level, kita bisa menghitung sampai tier mana karakter bisa naik.
   Angka biaya di layar sebelum konfirmasi menjadi pembanding.
4. **Tulis dan uji kode server.** Astralis menghitung upgrade dan mengirim
   level, EXP, tier, serta perubahan inventaris. Setelah itu, hasil di layar
   dan saldo diperiksa lagi setelah game dan server dimulai ulang.

Langkah 1–3 menunjukkan tiga cara melakukan RE: mengamati perilaku, membaca
format pesan, dan menyimpulkan aturan dari data. Langkah 4 adalah penerapan
dan pengujian. Hasil yang cocok membuktikan contoh itu berjalan sesuai harapan,
bukan bahwa kita tahu persis isi kode server resmi.

### Langkah 3 — Kapan perlu RE lagi?

| Situasi | Langkah berikutnya |
| --- | --- |
| Format pesan dan aturan sudah jelas | Fokus menulis atau memperbaiki kode Astralis. |
| Ada karakter baru, format tabel masih sama | Gunakan kembali alat pembaca tabel dan perbarui datanya. |
| Muncul pesan baru atau hasilnya membingungkan | Selidiki bagian yang belum dipahami, mulai dari log dan data client. |

### Pertanyaan untuk dilanjutkan

Kalau kita menekan Quick Tier-Up dan log server mencatat angka `2331`,
bagaimana kita tahu bahwa angka itu memang berarti Quick Tier-Up karakter?

### Rujukan untuk dibuka lagi

- [Hubungan Astralis dan Asterism](../README.md#compatibility)
- [Catatan pengujian saat level 0 muncul](superpowers/specs/2026-12-13-recruitment-2.0.0.154-design.md#client-verification)
- [Perhitungan dan hasil uji Quick Tier-Up](superpowers/specs/2026-12-13-quick-tier-up-design.md#inferring-the-target)
- [Kode yang menerima permintaan dan mengirim jawaban](../servers/game/messaging/character.zig#L46-L65) — `char_advance_auto_req`
- [Contoh penggunaan ulang data tabel untuk Gallery](shop-and-gallery.md#what-fills-the-style-and-furniture-gallery)

## 02 · Praktik: cocokkan satu aksi dari dua sisi

**Pertanyaan:** saat Quick Tier-Up **Disc**, nomor pesan apa yang dikirim
game dan nomor berapa yang diterima sebagai jawaban?

Kita memakai rekaman uji lokal `quick-disc-session`. `game.err.log` adalah
catatan server Astralis, sedangkan `Player.log` adalah catatan game. Keduanya
disimpan di `.opencode/evidence/` pada PC pengujian dan tidak ikut Git.

### 1. Cari permintaan di sisi server

Buka PowerShell dari folder utama Astralis, lalu jalankan:

```powershell
Set-Location .\.opencode\evidence\quick-disc-session
Select-String -Path .\game.err.log -SimpleMatch '_auto_req)'
```

`Select-String` mencari baris berisi teks tertentu, mirip Ctrl+F. Ini hasil
yang kita temukan saat mencari `_auto_req)`:

```text
game.err.log:26:info(agent_zone): [uid=1] received 3134 (disc_promote_auto_req), payload 37 bytes
```

| Potongan | Cara membacanya |
| --- | --- |
| `game.err.log:26` | PowerShell menemukan teks di baris 26 file `game.err.log`. |
| `info(agent_zone)` | Modul `agent_zone` mencatat informasi biasa. Nama file `.err.log` tidak berarti ada kesalahan. |
| `[uid=1]` | Sesi yang mengirim pesan terhubung ke pemain dengan ID 1. |
| `received 3134` | Server menerima pesan **jenis** 3134. Permintaan lain untuk aksi yang sama bisa memakai ID ini lagi. |
| `disc_promote_auto_req` | Nama yang Astralis berikan untuk jenis 3134. `req` berarti *request* atau permintaan. |
| `payload 37 bytes` | Panjang isi pesan adalah 37 byte. Baris ini tidak menampilkan isinya. |

**Yang kita tahu:** permintaan Quick Tier-Up Disc sampai ke server.
**Yang belum kita tahu dari baris ini:** apa jawabannya dan apakah level berubah.
Astralis [mencari nama berdasarkan ID](../servers/game/agent_zone.zig#L216-L227)
sebelum menulis log. Jadi kita tidak bisa menyimpulkan bahwa game mengirim
teks `disc_promote_auto_req` hanya karena nama itu muncul di sini.

### 2. Cari nomor yang sama di sisi game

Gunakan ID yang kita temukan setelah `received` untuk mencari catatan di sisi game.

```powershell
Select-String -Path .\Player.log -Pattern '3134.*false' -Encoding UTF8
```

Pola `.*` berarti boleh ada teks apa pun di antara ID dan `false`.
Pada rekaman ini, `false` menandai pesan yang tidak bersarang, bukan
kegagalan upgrade. `发送` berarti *kirim*, `接收` berarti *terima*.
Jika hurufnya tampil sebagai `????`, baca dua angka setelah teks itu.
Abaikan nomor baris sesudah `Player.log:`.

Hasil praktik: di baris 187270 `Player.log`, game mencatat `发送：3134，接收：3135`.

```text
Server menerima ID: 3134
Game mengirim ID:   3134
Game menerima ID:   3135
```

<details>
<summary>Cek jawaban setelah mencoba</summary>

Server mencatat `received 3134 (disc_promote_auto_req), payload 37 bytes`.
Game mencatat pengiriman `3134` dan penerimaan `3135`. Jadi, saat game
menulis *kirim*, server menulis *terima* untuk nomor permintaan yang sama.

Bagaimana kita tahu arti `3135`? [Daftar ID pesan](../generated/net_msg_id.zig#L293-L295)
menamainya `disc_promote_auto_succeed_ack`. Kita memeriksa definisinya,
bukan menganggap balasan selalu bernomor satu lebih besar.

**Tanya: Siapa yang menerima `3135`, dan apa yang sebenarnya diterima?**
Yang menerima adalah game di PC. Server menerima **permintaan** `3134`
("tolong naikkan Disc ini"), lalu game menerima **jawaban** `3135`
("berhasil, ini hasilnya"). `3135` adalah label jenis jawaban; isi jawabannya
mencakup level, fase, EXP, dan perubahan inventaris, sebagaimana terlihat di
[kode yang mengirim hasil upgrade](../servers/game/messaging/disc.zig#L62-L70).
Untuk permintaan ini, jawaban gagal punya label tersendiri, `3136`.

Nama dalam tanda kurung di log server ditambahkan oleh
[pencatat log Astralis](../servers/game/agent_zone.zig#L389-L416).
Dua catatan ini menunjukkan pertukaran pesan. Untuk memastikan level benar-benar
tersimpan, kita masih perlu memeriksa level setelah login ulang.

</details>

### 3. Temukan tempat server menuliskan level dalam balasan

Setelah mengenali `3135` sebagai balasan sukses, cari bentuk pesannya di
`generated/protocol.zig`. Namanya `DiscPromoteAutoResp` (`Resp` = *response*).
Gunakan `git rev-parse` untuk kembali ke folder utama Astralis dari folder log.

```powershell
Set-Location (git rev-parse --show-toplevel)
Select-String -Path .\generated\protocol.zig -SimpleMatch 'pub const DiscPromoteAutoResp = struct' -Context 0,6
```

Perintah ini menampilkan definisi pesan beserta enam baris sesudahnya.
Seperti formulir kosong, definisi menunjukkan kolom yang tersedia.
Angka `0` di situ adalah nilai bawaan, bukan hasil upgrade dari rekaman.
Pertanyaan praktik: **baris mana yang menyediakan kolom untuk level Disc setelah upgrade?**

**Tanya: Apakah kolomnya `Change`? Dari mana kita tahu harus mencari `DiscPromoteAutoResp`?**

Kolom level adalah `Level: u32 = 0` di [baris 8718](../generated/protocol.zig#L8718).
`Change: ?ChangeInfo = null` adalah kolom opsional untuk rincian perubahan lain,
misalnya perubahan inventaris. Saat [mengisi balasan](../servers/game/messaging/disc.zig#L65-L69),
server mengambil `Level` dari `disc.level` dan mengisi `Change` secara terpisah.

Mulai dari nama paket yang sudah ditemukan untuk `3135`: `disc_promote_auto_succeed_ack`.
Cari entri paket tersebut dan baca satu baris sesudahnya:

```powershell
Select-String -Path .\generated\net_msg_id.zig -SimpleMatch '.id = .disc_promote_auto_succeed_ack,' -Context 0,1
```

Di [entri itu](../generated/net_msg_id.zig#L2178-L2179), `message_name` tertulis
`"DiscPromoteAutoResp"`. Itulah nama yang dicari di `protocol.zig`.
`DiscPromoteAutoResp` adalah `struct` (bentuk data balasan); fungsi yang
dipanggil server untuk mengirim balasan itu bernama `scope.respond`.
