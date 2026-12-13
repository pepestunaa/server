# Log obrolan: reverse engineering di Astralis

**Astralis itu replika server asli Stella Sora?** Astralis adalah emulator: game aslinya tetap berjalan di PC, sedangkan Astralis menjalankan peran server. Logika server ditulis ulang dalam Zig. Sebagian fitur belum lengkap atau sengaja berbeda dari versi resmi.

**Reverse engineering (RE) dipakai buat apa?** Untuk mencari tahu apa yang diharapkan game dari server. Pengembang membandingkan tabel dari client, membaca definisi pesan, dan mengamati apa yang terjadi ketika pemain menekan tombol. Contohnya, Quick Tier-Up pernah membuat karakter terlihat level 0: jawaban “sukses” yang kosong ternyata belum cukup untuk memperbarui tampilan.

**Apakah membaca source Asterism saja cukup? Apakah RE cuma dilakukan sekali?** Asterism adalah patch di sisi client, salah satunya untuk mengarahkan game ke Astralis. Membaca kodenya menjelaskan perubahan pada client. Untuk menulis logika upgrade di server, kita juga perlu memahami permintaan game, aturan biaya, dan jawaban yang diharapkan. Temuan lama bisa dipakai lagi; RE dilanjutkan kalau ada perilaku yang belum dipahami.

**Mulai dari mana kalau ingin mencoba langsung?** Di sesi ini kita memilih satu aksi, Quick Tier-Up Disc, lalu membaca dua log dari rekaman pengujian yang sama (`quick-disc-session`). Kita bisa menyelidiki aksi itu tanpa menjalankan game kembali.

**Apa arti `received 3134 … payload 37 bytes`?** Di `game.err.log` baris 26, Astralis mencatat permintaan pemain `uid=1`. Nomor `3134` adalah jenis permintaan. Astralis mengenalinya sebagai `disc_promote_auto_req`. Angka `37` adalah ukuran isi permintaan dalam byte; log ini tidak memperlihatkan isinya.

**`Player.log` itu client atau apa? Kenapa dibandingkan dengan log server?** Client adalah aplikasi Stella Sora yang dimainkan. `Player.log` adalah file teks yang ditulis oleh aplikasi itu. Di baris 187270, `发送：3134` berarti game mengirim `3134`, dan `接收：3135` berarti game menerima `3135`. `false` menjawab “apakah pesan ini bersarang?”, bukan “apakah upgrade berhasil?”. Dengan mencocokkan dua log, kita tahu permintaan sampai ke Astralis dan balasannya sampai ke game. Dua baris itu saja belum membuktikan level Disc tersimpan.

**Bagaimana lanjut belajarnya?** Sempat dicoba panduan bernomor untuk menunjuk bagian yang membingungkan. Pilihan akhirnya: semua pertanyaan dan praktik dibahas langsung di chat. File ini hanya menyimpan ringkasan pertanyaan, jawaban, dan hasil yang benar-benar diamati.
