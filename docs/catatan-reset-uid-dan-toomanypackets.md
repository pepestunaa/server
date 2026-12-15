# Dari reset UID sampai menelusuri `TooManyPackets`

**15 Desember 2026 · Astralis · Stella Sora 2.0.0.154**

Saya mulai dengan akun kosong, lalu mengganti daftar empat karakter bonus
dengan ID dari tabel. Login sempat gagal. Petunjuk yang membawa saya ke
penyebabnya ternyata satu kata di ujung log: `TooManyPackets`.

Cuplikan Zig di bawah mengikuti kode latihan lokal. Tautan ke sumber
menunjukkan lokasi yang saya pelajari, termasuk kode sebelum latihan.

## 1. Setelah reset, kenapa skin saya hilang?

Saya menghentikan server, mengosongkan `store/`, lalu menjalankan
`zig build serve-all` dan mendaftar lagi. Sebelum reset ada UID 1 dan 2.
Sesudah registrasi pertama, saya menemukan `store/account/1` dan
`store/player/1.bin`.

| Data | Fungsinya |
| --- | --- |
| `store/account/1` | Identitas akun yang memakai UID 1. |
| `store/player/1.bin` | Progres UID 1, termasuk karakter dan entri Gallery yang dimiliki. |
| `store/session.bin` | Sesi login. |

Saat daftar akun kosong, SDK mulai dari
[`initial_uid = 1`](../servers/sdk/config.zon#L15). **Nomor UID bisa sama,
tetapi progresnya baru.** Memindahkan hanya `1.bin` saat server berhenti
akan mereset progres pemain itu tanpa menghapus identitas akunnya.

Saat registrasi, [server membuka skin bawaan](../servers/game/gameplay/registration.zig#L46-L56).
Waktu itu saya juga mengomentari seluruh pemanggilan `grant_bonus_characters()`.
Akibatnya kedua loop di dalamnya dilewati, termasuk loop bonus skin.
Hasil pemeriksaan save pertama:

| Karakter | ID karakter | Skin bawaan |
| --- | ---: | ---: |
| Amber | 103 | 10301 |
| Iris | 111 | 11101 |
| Noya | 112 | 11201 |

**Kenapa tidak langsung edit `1.bin`?** Server bisa memakai salinan pemain
di RAM dari [PlayerCache](../servers/game/store/PlayerCache.zig#L31-L46).
Saat membaca file, [`Save.load()`](../servers/game/store/player/Save.zig#L1005)
juga [memeriksa CRC32](../servers/game/store/player/Save.zig#L1102-L1110).
Kalau isi file berubah tanpa memperbarui nilai pemeriksa itu, server menolak
save. Untuk mengeditnya lewat Zig, fungsi pasangannya adalah
[`Save.save()`](../servers/game/store/player/Save.zig#L1118). Player Editor
masih di backlog.

## 2. Bagaimana saya menemukan seluruh ID karakter?

Awalnya saya mencoba `@intFromEnum(tables.character.Id)`. Masalahnya,
`Id` adalah **tipe** enum. `Id.Karin` adalah salah satu **nilai** yang
bisa diubah menjadi angka `157`. Saya butuh daftar angka, jadi saya
menelusuri tempat server membaca tabel.

1. Buka [character.zig](../servers/game/tables/character.zig#L8).
   Di bagian import, `raw_list` mengambil data dari `tables/Character`.
2. Tekan **Ctrl+F**, cari `raw_list`. `raw_list.len` memberi jumlah baris.
   Lanjutkan pencarian sampai menemukan `result[index] = entry.id`.
3. Baca [blok yang mengelilingi baris itu](../servers/game/tables/character.zig#L70-L75).
   Ternyata kode pengumpul ID sudah ada. Saya hanya menambahkan `pub`
   supaya `reward.zig` bisa mengakses `ids`.

```zig
pub const ids: [count]u32 = blk: {
    var result: [count]u32 = undefined;
    for (raw_list, 0..) |entry, index| result[index] = entry.id;

    break :blk result;
};
```

Cara saya membacanya: siapkan satu tempat untuk setiap baris tabel.
`entry` adalah baris yang sedang dibaca, sedangkan `index` menghitung dari
nol. Tiga ID pertama di [Character.zon](../assets/tables/Character.zon#L1-L161)
adalah `103`, `107`, `108`. Jadi `result[0]` berisi `103`, bukan `0`.
`break :blk result` menjadikan array yang sudah terisi sebagai nilai `ids`.

Di [`grant_bonus_characters()`](../servers/game/gameplay/reward.zig#L275)
saya mengganti daftar manual dengan `const ids = tables.character.ids;`.
Tabel versi ini berisi 46 ID. Ada 43 karakter yang bisa dimainkan dan tiga
entri Spellbound Golem (`997`, `998`, `999`). Berikut filter yang saya pakai
di dalam `for (ids) |id|`:

```zig
if (id == 997 or id == 998 or id == 999)
    continue;

if (mutation.read().characters.get(id) != null)
    continue;
```

Di [`player_data_req()`](../servers/game/messaging/player_data.zig#L13-L35)
saya mengaktifkan lagi pemanggilan fungsi, tetapi membiarkan pembatas
`if (scope.player.uid == 2)` dalam komentar. Sekarang bonus berlaku untuk
**setiap akun terdaftar** yang meminta data pemain, termasuk UID 1.

## 3. Dari mana saya tahu harus membuka `Scope.zig`?

Saat mencoba login dengan bonus massal, saya melihat:

```text
warning(agent_zone): failed to handle HTTP request from 127.0.0.1:56818: TooManyPackets
```

`agent_zone` adalah [tempat peringatan ditulis](../servers/game/agent_zone.zig#L106).
Untuk menemukan tempat error muncul, saya mengambil kata paling spesifik,
`TooManyPackets`, lalu mencarinya di seluruh proyek dengan **Ctrl+Shift+F**.
Cara mengulang pencarian dari terminal di folder utama Astralis:

```powershell
git grep -n TooManyPackets -- servers/game
```

Ketiga hasilnya ada di [Scope.zig](../servers/game/Scope.zig#L254-L299):

| Baris | Apa yang saya temukan? |
| --- | --- |
| 265 | Deklarasi nama error. Belum menjelaskan kapan error muncul. |
| 283 | `beginFrame()` menolak paket berikutnya saat semua tempat sudah terisi. |
| 286 | Error yang sama juga bisa muncul jika panjang data tidak muat dalam `u32`. |

Saya mulai dari kondisi di baris 282:

```zig
if (response.len == response.frames.len)
    return error.TooManyPackets;
```

Saya mencari `frames` di file yang sama. Deklarasinya `[max_packets]Frame`,
dan `max_packets` bernilai `128`. Di `append()`, `response.len += 1`
dijalankan setiap kali satu paket berhasil ditambahkan. Jadi paket ke-129
ditolak. Ini batas **jumlah paket dalam satu respons HTTP**, bukan batas
jumlah karakter di akun.

## 4. Kenapa 40 karakter baru bisa melewati batas 128 paket?

Saya kembali ke perubahan terakhir: loop pemberian karakter. Untuk
menelusurinya sendiri, cari nama berikut secara berurutan dengan **Ctrl+Shift+F**:

1. `recordNewCharacter` di [mutation.zig](../servers/game/gameplay/mutation.zig#L83-L92)
   menandai setiap karakter baru di `new_characters`.
2. `newCharacterIterator()` membaca daftar itu. Salah satu pemakainya adalah
   [`sendNewTrekkerAffinityQuests()`](../servers/game/notify/quest.zig#L42-L57).
3. Di sana ada loop karakter, lalu loop quest di dalamnya. Perhatikan
   **posisi** `sendProto()` di loop paling dalam:

```zig
try scope.sink.sendProto(.quest_change_notify, &update);
```

Artinya satu paket dikirim **per quest**. Saya mencocokkan ID karakter dengan
`char_id` di [AffinityQuest.zon](../assets/tables/AffinityQuest.zon).
Untuk akun yang semula punya tiga karakter, hitungannya:

```text
43 karakter playable − 3 starter = 40 karakter baru
40 karakter × 9 Affinity Quest  = 360 notifikasi
Kapasitas satu respons         = 128 paket
```

Angka 360 adalah jumlah notifikasi yang akan dibuat jika loop selesai.
Server sudah menolak paket sebelum semuanya terkirim. Ketiga ID Golem
tidak punya Affinity Quest, jadi memfilter mereka saja tidak cukup.

## 5. Kenapa perbaikannya di `reward.zig`?

Saya memeriksa apa yang sudah dikirim saat login. Di
[`player_data.zig`](../servers/game/messaging/player_data.zig#L294-L320),
server membangun daftar karakter dengan `player_view.character()`.
Di [view/player.zig](../servers/game/view/player.zig#L31-L50), setiap
karakter sudah membawa `AffinityQuests` dalam respons utama.

Jadi saya mengomentari baris berikut **hanya di `grant_bonus_characters()`**:

```zig
// mutation.recordNewCharacter(id);
```

`unlockCharacter()` tetap menambahkan karakter. Yang berhenti adalah
pencatatan untuk notifikasi tambahan saat login. Jalur
[gacha](../servers/game/gameplay/reward.zig#L199) tetap mencatat karakter baru.
Setelah perubahan ini, saya berhasil login tanpa menaikkan `max_packets`.

### Hasil yang saya periksa

| Pemeriksaan | Hasil |
| --- | --- |
| Registrasi setelah reset | UID 1, tiga karakter dan tiga skin bawaan. |
| Login setelah perbaikan | Berhasil. |
| Save UID 1 terakhir | 46 ID karakter, 46 skin bawaan, 89 skin tambahan. |

**Kenapa 46, padahal targetnya 43?** Save terakhir masih memuat `997–999`.
`continue` hanya melewati pemberian ID tersebut. Ia tidak menghapus karakter
yang sudah tersimpan. Untuk membuktikan hasil filter dari awal, perlu
menguji akun baru dengan filter aktif sejak pemberian bonus pertama.

Pelajaran yang bisa saya pakai lagi: cari nama error, baca kondisi sebelum
`return`, lalu telusuri siapa yang membuat kondisi itu terpenuhi. Dalam
kasus ini, `Scope.zig` menunjukkan batasnya dan loop quest menjelaskan
kenapa batas itu terlewati.
