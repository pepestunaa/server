# Catatan belajar: bonus karakter dan skin untuk satu akun

**13 Desember 2026 · Astralis · Client 2.0.0.154**

Target latihan saya: memberi Kaede, Karin, Wraith, dan Eleanor ke **UID 2**,
lalu membuka skin tambahan untuk semua karakter yang dimiliki akun itu.

## Kenapa Karin belum muncul setelah saya menambahkannya ke daftar starter?

Saya menemukan Karin di [Character.zon](../assets/tables/Character.zon#L2887-L2895)
dengan ID `157`. [Tabel nama](../assets/tables/lang/Character.zon#L39)
menghubungkan `Character.157.1` dengan nama Karin. Tabel itu menjelaskan
karakter yang tersedia. Untuk tahu siapa yang memilikinya, server membaca
[koleksi di save pemain](../servers/game/store/player/Save.zig#L450-L457).

Awalnya saya menambahkan `@intFromEnum(tables.character.Id.Karin)` ke
[`starter_characters`](../servers/game/gameplay/registration.zig#L123-L127).
Build berhasil, tetapi login ulang tidak memberikan Karin. Ternyata
[`register()`](../servers/game/gameplay/registration.zig#L21-L61) hanya
memakai daftar itu saat membuat pemain baru. UID 2 sudah punya save.

## Di mana saya menaruh pengecekan UID?

Percobaan menaruh `if` untuk mengecek UID di dalam array starter gagal. Daftar
itu ditentukan saat kompilasi, sedangkan UID baru diketahui ketika server
menangani permintaan. Saya mengembalikan daftar starter ke Iris, Noya,
dan Amber, lalu memindahkan pengecekan ke
[`player_data_req`](../servers/game/messaging/player_data.zig#L17-L35).

```zig
if (scope.player.uid == 2) {
    try gameplay.reward.grant_bonus_characters(
        scope.mutation(),
        scope.gpa,
        scope.now,
    );
}
```

Server memanggil fungsi ini setelah memastikan pemain sudah terdaftar
dan sebelum mengirim data ke game. Di [loop karakter](../servers/game/gameplay/reward.zig#L275-L303),
saya mengecek kepemilikan sebelum mengubah data:

```zig
if (mutation.read().characters.get(id) != null)
    continue;
```

Loop melewati Kaede karena saya sudah memilikinya. Levelnya tetap 90.
Karin, Wraith, dan Eleanor
belum dimiliki. Server mencatat perolehan ketiganya dan membuka skin bawaan.
Itu sebabnya koleksi bertambah **dari 26 menjadi 29**, meski ada empat nama
di daftar bonus.

Saya sempat mengira tanpa `continue` karakter akan dobel. Ternyata
[`unlockCharacter()`](../servers/game/gameplay/reward.zig#L259-L273) juga
mengecek kepemilikan. Pengecekan awal mencegah server memanggil
`mutation.modify()` dan `recordNewCharacter()` lagi untuk karakter lama.

## Bagaimana saya membuka skin untuk seluruh koleksi?

Di [Handbook.zon](../assets/tables/Handbook.zon#L1218-L1249), satu kostum
Karin punya dua ID. Saat memilih kostum, game memakai `skin_id = 15703`.
Saat mencatat kepemilikan, server memberikan `id = 415703` ke
[`unlockHandbook()`](../servers/game/store/Player.zig#L228-L237).

| Kondisi Gallery tipe 1 | Contoh Karin | Aturan |
| --- | --- | --- |
| `10` | `15701` | Skin bawaan terbuka bersama karakter. |
| `13` | `15702` | [Memakai skin ini](../servers/game/gameplay/character_progression.zig#L323-L346) perlu advancement 3. |
| `61` | `15703`, `15704` | Skin tambahan yang saya buka lewat bonus. |

Awalnya saya memfilter skin memakai daftar empat karakter bonus. Saat
filter itu dihapus dan hanya `type` yang diperiksa, skin untuk karakter
yang belum dimiliki juga ikut lolos. Di [loop skin](../servers/game/gameplay/reward.zig#L305-L320)
saya akhirnya memakai tiga pemeriksaan:

```zig
if (skin.type != tables.handbook.skin_type or skin.condition != 61)
    continue;

if (mutation.read().characters.get(skin.character_id) == null)
    continue;

if (mutation.read().hasHandbook(skin.id))
    continue;
```

Perbedaan yang paling membantu saya: **saat memberi karakter, lewati yang
sudah dimiliki (`!= null`). Saat memberi skin, lewati yang karakternya belum
dimiliki (`== null`).** Loop skin berjalan setelah loop karakter, jadi
karakter lama maupun yang baru diperoleh ikut diperiksa.

Kalau ketiga pemeriksaan tadi lolos, barulah saya mengubah data pemain:

```zig
const player = mutation.modify(.{});

if (try player.unlockHandbook(allocator, skin.id)) {
    mutation.recordHandbookType(tables.handbook.skin_type);
}
```

`unlockHandbook()` mengembalikan `true` saat berhasil menambahkan entri
baru. Saat itu `recordHandbookType()` menandai kategori skin di Gallery
agar server mengirim pembaruannya ke game.

## Hasil di save UID 2

| Yang diperiksa | Sebelum bonus skin | Sesudah bonus skin |
| --- | ---: | ---: |
| Karakter dimiliki | 29 | 29 |
| Skin tambahan yang bisa diperoleh untuk koleksi ini | 55 | 55 |
| Skin tambahan terbuka | 13 | 55 |
| Skin terbuka untuk karakter yang belum dimiliki | 0 | 0 |

Ada **42 skin tambahan** yang baru terbuka, termasuk entri Karin `415703`
dan `415704`. Angka ini menunjukkan kepemilikan di save. Untuk memeriksa
kostum yang dipakai, langkah berikutnya adalah memilih skin Karin `15703`
di game dan melihat apakah pilihan itu bertahan setelah login ulang.

Perubahan kode: [bonus karakter untuk UID 2](https://github.com/pepestunaa/server/commit/5ec435103a1e8e5c354f82e5c18d666dead504f3)
dan [filter skin tambahan](https://github.com/pepestunaa/server/commit/8d4137ee74cf4a1219c1aacf8f19c9c7b73cfe6f).
