# Catatan belajar reverse engineering di Astralis

**Lanjut dari [03.1 — Periksa arti ID](#031-periksa-arti-id).** Kamu sudah
mencocokkan `3134` di dua log dan menemukan balasan `3135` di sisi game.

## Peta belajar

Kerjakan satu langkah kecil setiap kali. Centang langkah setelah kamu bisa
menjelaskan hasilnya. Nomor seperti `03.2` tetap sama meskipun catatannya
bertambah. Klik tautan atau tekan **Ctrl+F** dan cari `### 03.2` di editor.

- [x] **01** — [Kenali peran client, Asterism, dan Astralis](#011-kenali-peran-masing-masing)
- [x] **02.1** — [Baca permintaan di server](#021-cari-permintaan-di-sisi-server)
- [x] **02.2** — [Cocokkan dengan log game](#022-cari-nomor-yang-sama-di-sisi-game)
- [ ] **03.1** — [Periksa arti ID](#031-periksa-arti-id)
- [ ] **03.2** — [Bedakan balasan dan notifikasi](#032-bedakan-balasan-dan-notifikasi)
- [ ] **04.1** — [Baca format permintaan](#041-baca-format-permintaan)
- [ ] **04.2** — [Bandingkan dengan format balasan](#042-bandingkan-dengan-format-balasan)
- [ ] **05.1** — [Ikuti permintaan di kode server](#051-ikuti-permintaan-di-kode-server)
- [ ] **05.2** — [Temukan kapan level berubah](#052-temukan-kapan-level-berubah)
- [ ] **06.1** — [Periksa bukti setelah login ulang](#061-periksa-bukti-setelah-login-ulang)
- [ ] **06.2** — [Coba sendiri dengan Trekker](#062-coba-sendiri-dengan-trekker)

### Kalau macet

Cukup sebutkan nomor langkah dan apa yang terjadi. Contoh:
**“03.2 — baris pertama muncul, tapi perintah kedua kosong.”**
Kalau ada pesan error, salin barisnya atau kirim tangkapan layar.
Kalau yang membingungkan konsepnya, misalnya **“04.1 — kenapa ada angka 0?”**,
itu juga cukup.

Semua perintah memakai **PowerShell**. Kalau muncul `Cannot find path`,
jalankan `Get-Location` untuk melihat folder aktif. Untuk kembali ke folder
utama Astralis dari subfolder mana pun di repo ini, jalankan:

```powershell
Set-Location (git rev-parse --show-toplevel) -PassThru
```

Hasilnya harus folder yang berisi `build.zig`, `generated` dan `servers`.
Jika muncul `not a git repository`, buka PowerShell dari folder Astralis.
Langkah 02, 03.2, dan 06.2 memakai rekaman lokal. Kalau rekamannya tidak
tersedia, kamu tetap bisa memakai cuplikan di 02 untuk mulai dari 03.1.

## 01 · Apakah RE cukup sekali? Apa hubungannya dengan Asterism?

**Jawaban singkat:** hasil RE bisa dipakai berkali-kali. Kita kembali menyelidiki
client kalau ada pertanyaan yang belum terjawab, misalnya saat fitur baru muncul
atau hasil di layar berbeda dari yang kita harapkan.

### 01.1 Kenali peran masing-masing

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

### 01.2 Ikuti satu kasus nyata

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

### 01.3 Kapan perlu RE lagi?

| Situasi | Langkah berikutnya |
| --- | --- |
| Format pesan dan aturan sudah jelas | Fokus menulis atau memperbaiki kode Astralis. |
| Ada karakter baru, format tabel masih sama | Gunakan kembali alat pembaca tabel dan perbarui datanya. |
| Muncul pesan baru atau hasilnya membingungkan | Selidiki bagian yang belum dipahami, mulai dari log dan data client. |

Kita akan menyelidiki Quick Tier-Up **Disc** lebih dulu, lalu mengulangi
caranya untuk **Trekker** di [06.2](#062-coba-sendiri-dengan-trekker).

### Rujukan untuk dibuka lagi

- [Hubungan Astralis dan Asterism](../README.md#compatibility)
- [Catatan pengujian saat level 0 muncul](superpowers/specs/2026-12-13-recruitment-2.0.0.154-design.md#client-verification)
- [Perhitungan dan hasil uji Quick Tier-Up](superpowers/specs/2026-12-13-quick-tier-up-design.md#inferring-the-target)
- [Kode yang menerima permintaan dan mengirim jawaban](../servers/game/messaging/character.zig#L46-L65) — `char_advance_auto_req`
- [Contoh penggunaan ulang data tabel untuk Gallery](shop-and-gallery.md#what-fills-the-style-and-furniture-gallery)

## 02 · Praktik: cocokkan satu aksi dari dua sisi

**Pertanyaan:** saat Quick Tier-Up **Disc**, nomor pesan apa yang dikirim
game dan nomor berapa yang diterima sebagai jawaban?

**Client** adalah aplikasi Stella Sora yang kamu jalankan di PC dan tempat
kamu menekan tombol Quick Tier-Up. **Server** adalah program Astralis yang
menerima permintaan itu. Walaupun keduanya berjalan di PC yang sama, masing-masing
punya sudut pandang sendiri:

| File yang dibaca | Siapa yang menulisnya? | Apa yang kita cari? |
| --- | --- | --- |
| `game.err.log` (02.1) | Server Astralis | Apakah permintaan dari game sampai? |
| `Player.log` (02.2) | Client Stella Sora (Unity) | Nomor pesan apa yang game kirim dan balasan apa yang game terima? |

**Tujuan tahap 02:** ikuti satu aksi dari tombol sampai balasannya dengan
mencocokkan kedua catatan. `Player.log` adalah file teks, bukan aplikasi
client atau file simpanan pemain. Yang kita buka di `quick-disc-session`
adalah salinan log dari pengujian sebelumnya, jadi game tidak perlu berjalan.
Kedua log tersimpan di `.opencode/evidence/` pada PC pengujian dan tidak ikut Git.

### 02.1 Cari permintaan di sisi server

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

### 02.2 Cari nomor yang sama di sisi game

Masih di folder `quick-disc-session`, cari ID yang tadi muncul setelah `received`.

```powershell
Select-String -Path .\Player.log -Pattern '3134.*false' -Encoding UTF8
```

Pola `.*` berarti boleh ada teks apa pun di antara ID dan `false`.
Ini hasil yang kamu dapatkan:

```text
Player.log:187270:处理消息，发送：3134，接收：3135，是否为嵌套消息�?false
```

| Teks | Artinya dari sudut pandang game |
| --- | --- |
| `Player.log:187270` | Lokasi hasil pencarian. Angka ini nomor baris. |
| `处理消息` | Game sedang memproses pesan. |
| `发送：3134` | Game mengirim permintaan jenis `3134`. |
| `接收：3135` | Game menerima balasan jenis `3135`. |
| `是否为嵌套消息…false` | Apakah ini pesan bersarang? Tidak. `false` di sini tidak menyatakan upgrade gagal. |

Jika sebagian karakter muncul sebagai `�` atau `????`, cocokkan dua ID
setelah nomor baris. Jangan memakai nomor baris untuk memasangkan kedua log.

```text
Game mengirim 3134  ──────►  Astralis menerima 3134 (isi 37 byte)
Game menerima 3135  ◄──────  balasan untuk permintaan tadi
```

**Cek:** angka `3134` muncul di dua sisi dengan arah berlawanan. Baris ini
belum memberi tahu kita arti `3135`. Itu yang akan kita periksa berikutnya.

## 03 · Apa arti nomor pesan?

### 03.1 Periksa arti ID

**Pertanyaan:** bagaimana kita tahu `3135` berarti berhasil atau gagal?

Mulai di sini kalau terminalmu masih di `quick-disc-session`. Baris pertama
mengembalikanmu ke folder utama Astralis. **Mulai sekarang semua perintah
dijalankan dari folder utama.**

```powershell
Set-Location (git rev-parse --show-toplevel) -PassThru
Select-String -Path .\generated\net_msg_id.zig -SimpleMatch 'disc_promote_auto_' | Select-Object -First 3
```

Cari tiga nama yang memiliki awalan sama. Cocokkan angka di sebelah kanan
`=` dengan angka yang kamu lihat di 02.2. `req` berarti permintaan dan
`ack` berarti balasan. **Cek:** mana ID permintaan, balasan sukses, dan
balasan gagal? Mana yang benar-benar muncul di log?

Kalau hasilnya kosong, salin awalan persis dari 02.1 sampai `auto_`.
Kamu juga bisa membuka [daftar ID](../generated/net_msg_id.zig#L293-L295)
dan mencari `disc_promote_auto_` dengan Ctrl+F.

<details>
<summary>Periksa jawaban 03.1</summary>

| ID | Nama di Astralis | Terlihat di dua baris log tadi? |
| --- | --- | --- |
| `3134` | `disc_promote_auto_req` | Ya, permintaan |
| `3135` | `disc_promote_auto_succeed_ack` | Ya, balasan sukses |
| `3136` | `disc_promote_auto_failed_ack` | Tidak, ini kemungkinan balasan gagal |

Kita mengetahui maknanya dari daftar ID, bukan dari rumus “tambah satu”.
Balasan sukses juga belum membuktikan level tersimpan. Lihat kasus level 0
di 01.2.

</details>

### 03.2 Bedakan balasan dan notifikasi

**Pertanyaan:** selain balasan utama, apakah ada pesan lain yang ikut tiba?
Ulangi pencarian dengan `true` untuk mencari pesan bersarang, yaitu pesan
tambahan yang ikut dalam balasan. Ambil satu contoh saja.

```powershell
Select-String -Path .\.opencode\evidence\quick-disc-session\Player.log -Pattern '3134.*true' -Encoding UTF8 | Select-Object -First 1
```

Bandingkan angka setelah `接收` dengan hasil 02.2. Cari arti angka baru
itu di `net_msg_id.zig`. Ganti `NNNN` dengan angka yang kamu temukan:

```powershell
Select-String -Path .\generated\net_msg_id.zig -SimpleMatch '= NNNN,'
```

**Cek:** nomor yang dikirim tetap `3134`, tetapi nomor yang diterima berbeda.
Kalau pencarian kedua kosong, pastikan kamu mengganti `NNNN`, menyisakan
spasi sesudah `=` dan tetap menulis koma di akhir.

<details>
<summary>Periksa jawaban 03.2</summary>

Pada rekaman ini, contoh pertama adalah `10006`, yaitu `quest_change_notify`.
Ini pemberitahuan perubahan misi. Balasan utama untuk Quick Tier-Up tetap `3135`.
Jadi satu aksi bisa menghasilkan beberapa baris di log game.

</details>

## 04 · Data apa yang bisa dibawa pesan?

### 04.1 Baca format permintaan

**Pertanyaan:** apakah game mengirim level tujuan secara langsung?
Lihat definisi pesan Protobuf, yaitu daftar kolom yang bisa dibawa pesan.
`-Context 0,4` menampilkan baris yang cocok beserta empat baris setelahnya.

```powershell
Select-String -Path .\generated\protocol.zig -SimpleMatch 'pub const DiscPromoteAutoReq = struct' -Context 0,4
```

**Cek:** temukan `DiscId` dan `Items`. Apakah ada kolom `Level`?
Jika output terpotong, buka [definisi permintaan](../generated/protocol.zig#L8663-L8667).
`DiscId: u32 = 0` menunjukkan nilai awal di kode. Itu tidak membuktikan
bahwa pemain menggunakan Disc bernomor 0.

### 04.2 Bandingkan dengan format balasan

Ganti `Req` (*request*, permintaan) menjadi `Resp` (*response*, balasan).

```powershell
Select-String -Path .\generated\protocol.zig -SimpleMatch 'pub const DiscPromoteAutoResp = struct' -Context 0,6
```

**Cek:** cari kolom yang hanya muncul di balasan. Kalau dua hasil terlihat
sama, cek lagi akhiran `Req` dan `Resp` di [definisi balasan](../generated/protocol.zig#L8715-L8721).

<details>
<summary>Periksa jawaban 04.1 dan 04.2</summary>

Permintaan membawa `DiscId` dan daftar `Items`. Balasan menyediakan `Phase`
(tier), `Level`, `Exp` dan `Change` (perubahan seperti inventaris). Keduanya
juga mendefinisikan `NextPackage`. Tidak ada kolom target level di permintaan.

Format memberi tahu kita data apa yang **bisa** ada. Angka `37 bytes` di
02.1 hanya ukuran. Keduanya belum cukup untuk menyebut ID Disc atau jumlah
item yang persis dikirim pada sesi itu.

</details>

## 05 · Bagaimana Astralis mengolah permintaan?

### 05.1 Ikuti permintaan di kode server

**Pertanyaan:** siapa yang menghubungkan format pesan dengan perhitungan?
Cari fungsi penerima permintaan (*handler*) memakai nama dari 03.1.

```powershell
Select-String -Path .\servers\game\messaging\disc.zig -SimpleMatch 'pub fn disc_promote_auto_req(' -Context 0,19
```

Fokus pada tiga bagian di [fungsi ini](../servers/game/messaging/disc.zig#L52-L71):

1. `scope.source.read` membaca permintaan.
2. `progression.promoteAuto` menjalankan aturan upgrade.
3. `scope.respond` mengirim hasil jika perhitungan berhasil.

**Cek:** cari di mana `request.DiscId` dipakai dan dari mana `.Level` diisi.
Jika baris panjang terpotong, gunakan Ctrl+F di file untuk mencari `promoteAuto`.

### 05.2 Temukan kapan level berubah

Buka [fungsi `promoteAuto`](../servers/game/gameplay/disc_progression.zig#L100-L156)
di `servers/game/gameplay/disc_progression.zig`. Mulai dari `pub fn promoteAuto(`
dan cari tiga potongan ini **di dalam fungsi tersebut**:

| Potongan | Pertanyaan saat membaca |
| --- | --- |
| `costs.validate(player)` | Kapan server memeriksa kecukupan sumber daya? |
| `costs.apply(writable, receipt)` | Kapan biaya dipotong? |
| `writable_disc.level =` | Kapan level hasil perhitungan ditulis ke data pemain? |

**Cek:** pemeriksaan biaya harus muncul sebelum pemotongan dan penulisan
level. Kalau menemukan beberapa kecocokan, periksa nama fungsi di atasnya.
Menulis ke data pemain di memori belum membuktikan data bertahan saat restart.

## 06 · Uji kesimpulanmu

### 06.1 Periksa bukti setelah login ulang

Baca bagian [Client verification](superpowers/specs/2026-12-13-quick-tier-up-design.md#client-verification)
dari pengujian terdahulu. Cari `Labor of Love` (nama Disc) dan paragraf
`After restarting`. Catat level sebelum upgrade, setelah upgrade, dan setelah
restart. Jika menemukan dua level akhir, bedakan Disc dari karakter Kaede.

**Cek:** bukti mana yang menunjukkan server membalas sukses, dan bukti mana
yang menunjukkan hasilnya masih ada setelah login ulang?

<details>
<summary>Periksa jawaban 06.1</summary>

`3135` menunjukkan balasan sukses. Laporan uji mencatat Labor of Love dari
level 15 tier 1 menjadi level 80 tier 8. Setelah game dan server dimulai
ulang, Disc tetap level 80 tier 8. Ini hasil pengujian terdahulu, bukan
informasi yang bisa kita baca dari angka `3135` saja.

</details>

### 06.2 Coba sendiri dengan Trekker

Ulangi 02.1 dan 03.1 untuk karakter. Kali ini coba cari sendiri nama yang
perlu dimasukkan ke pencarian kedua.

```powershell
Select-String -Path .\.opencode\evidence\quick-trekker-session\game.err.log -SimpleMatch '_auto_req)'
```

**Cek:** catat ID permintaan, ukuran isi, dan dua kemungkinan ID balasan.
Kalau belum tahu kata kunci pencarian, ambil nama dalam tanda kurung dan
hapus tiga huruf terakhir (`req`). Jika rekamannya tidak tersedia, cari
`char_advance_auto_` langsung di daftar ID dan tandai ukuran isi sebagai
belum diketahui.

<details>
<summary>Periksa jawaban 06.2</summary>

```powershell
Select-String -Path .\generated\net_msg_id.zig -SimpleMatch 'char_advance_auto_' | Select-Object -First 3
```

Log server mencatat `2331` (`char_advance_auto_req`), dengan isi 35 byte.
Daftar ID memetakan `2332` ke sukses dan `2333` ke gagal. Untuk tahu yang
mana yang benar-benar diterima game, cari bukti tambahan di laporan 06.1.

</details>
