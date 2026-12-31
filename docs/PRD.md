# PRD Wyrmwatch

1 November 2026 · Saidil Halim

## Ringkasan

App Claude Usage yang sudah ada dikembangkan menjadi **Wyrmwatch** ("Guarding your focus, your music, and your AI agents, right from the notch."): satu notch app produktivitas untuk MacBook. Isinya empat modul: Pomodoro, Claude Usage, Apple Music, dan info dasar. Semua animasinya halus, tapi pemakaian CPU saat idle tetap mendekati nol.

**Tujuan**

- Satu tempat di notch untuk fokus kerja: timer, status Claude, dan musik, tanpa membuka app lain.
- Tampilan dan perilaku yang sama di layar MacBook maupun monitor eksternal (lewat notch virtual).
- Animasi terasa premium tapi ringan: CPU di bawah 1% saat idle dan di bawah 5% saat animasi berjalan.
- Modul Pomodoro punya identitas visual sendiri yang menyatu dengan maskot naga merah.

**Bukan tujuan (versi ini)**

- File shelf (drag & drop file ke notch).
- Daftar lagu, favorit, shuffle, dan repeat untuk Spotify dan YouTube Music (lagu, cover, dan kontrol dasarnya didukung lewat mediaremote-adapter). Pemutar lain dan video YouTube tidak ditampilkan.
- Pengganti HUD volume dan brightness.
- Sinkronisasi antarperangkat dan akun.
- Distribusi di Mac App Store, karena app ini memakai AppleScript dan berjalan tanpa sandbox.

## Kondisi saat ini dan keputusan

Keputusannya: disatukan dan dikembangkan di repo yang sudah ada (sebelumnya `claude-usage-ui`, sekarang `notchwyrm`), bukan app baru. Fondasi notch di repo ini sudah matang, jadi tinggal ditambah modul.

**Yang sudah ada di repo (±3.600 baris Swift, Swift Package, macOS 14+)**

| Bagian | File | Status |
| --- | --- | --- |
| Window notch fixed-size (shape yang dianimasikan, bukan window) | `Notch/NotchWindow.swift` | Dipakai ulang |
| Bentuk notch dengan flare dan radius yang bisa dianimasikan | `Notch/NotchView.swift` (`NotchShape`) | Dipakai ulang |
| State closed / live / pop / expanded | `NotchModel` | Diperluas jadi berbasis modul |
| Hover 180 ms untuk buka, 300 ms untuk tutup, click-through saat tertutup | `NotchWindowController` | Dipakai ulang |
| Kurva open spring(0.46, 0.8), close spring(0.36, 1) | `NotchView` | Jadi standar semua modul |
| Mode Auto / Menu bar / Notch | `DisplayMode.swift` | Ditambah notch virtual |
| Usage, limit, sesi, forecast, notifikasi | `PlanLimitClient`, `SessionMonitor`, `UsageTracker`, dll. | Dipindah ke modul Claude |
| Slot maskot (hidden, peek, working, alert, done, sleep) | `Views/WyrmSlot.swift` (`WyrmSlot`), `Views/DragonSpriteView.swift` | Naga sprite "Dragon - Fully Animated" oleh Cethiel (CC0), diwarnai biru tengah malam, lihat `docs/MASCOT.md` |
| Tema hitam frosted dan silver | `Views/Theme.swift` | Jadi design system semua modul |

**Kenapa disatukan**

1. Notch hanya satu. Dua app yang sama-sama memasang panel di level `.statusBar + 1` akan berebut hover, klik, dan animasi.
2. Logika layar (deteksi notch, ganti monitor, click-through) sudah ada dan teruji lewat `--selftest`. Membuat ulang di app baru berarti menduplikasi kode yang sudah jalan.
3. Satu proses, satu timer pointer, satu login item. Lebih hemat RAM dan energi dibanding dua app.
4. Naga merah dan tema hitam-silver jadi identitas yang konsisten untuk semua modul.

**Konsekuensi**

- Nama app diganti menjadi **Wyrmwatch** (repo `Wyrmwatch`) karena isinya tidak lagi hanya Claude.
- Kode Claude dirapikan ke folder `Modules/Claude/` supaya modul lain tidak bergantung padanya.

## Model tampilan dan prioritas

Notch punya empat state, sama seperti sekarang. Bedanya, isi state live dan pop kini ditentukan oleh modul dengan prioritas tertinggi.

| State | Kapan | Ukuran (lebar × tinggi) | Isi |
| --- | --- | --- | --- |
| Closed | Tidak ada modul aktif | Lebar notch × tinggi notch | Hitam polos, menyatu dengan notch fisik |
| Live | Ada modul aktif | Lebar notch + 2 × 64 pt × tinggi notch | Claude: wyrm di kiri. Musik: cover + visualizer. Pomodoro: wyrm di kiri, waktu silver di kanan (bergantian dengan nama tugas tiap 4 detik). Kalau beberapa modul aktif, bergantian tiap 6 detik |
| Pop | Event sesaat (sesi Claude selesai, Pomodoro atau Timer selesai, lagu berganti) | 320 × tinggi notch + 60 pt | Satu baris: gambar 40 pt, dua baris teks, satu aksi utama |
| Expanded | Hover 180 ms atau klik | 620 × (tinggi notch + 10 + tinggi halaman + 16). Tinggi mengikuti isi tab | Header dibelah kamera + satu halaman (Home, Focus, Music, Claude) |

Fungsi: closed tidak mengganggu sama sekali, live memberi satu info terpenting tanpa membuka apa pun, pop memberi tahu kejadian sesaat, dan expanded memberi kontrol lengkap.

**Prioritas modul di state live** (yang teratas menang)

1. Pomodoro sedang berjalan (fokus atau istirahat)
2. Claude sedang bekerja (sesi `busy`)
3. Usage Claude di atas 90%
4. Musik sedang diputar
5. Usage Claude di atas batas peringatan (default 80%)
6. Tidak ada yang aktif: closed

**Aturan event pop**

- Pop menyela state live selama 5 detik, lalu kembali. Kalau kursor ada di atasnya, pop tetap terbuka (perilaku yang sudah ada).
- Kalau dua event datang bersamaan, keduanya diantrekan. Urutan: Pomodoro selesai, sesi Claude selesai, lalu lagu berganti.
- Lagu berganti hanya memunculkan pop singkat (2,5 detik) dan bisa dimatikan di Settings.
- Saat expanded, pop tidak muncul. Event cukup ditandai di dalam panel.

**Isi state expanded** (sejak 31 Des 2026 ditata seperti jam kronograf: satu dial tepat di bawah kamera, satu kolom di kiri dan kanannya, saling mencerminkan. Menggantikan layout kartu.)

Lebar tetap ±640 pt (panel 620 + flare). Tinggi mengikuti isi tab aktif (`GeometryReader`, spring response 0,45, damping 0,8). Window tetap 680 × 420 dan tidak pernah di-resize.

1. **Header**: grid 3 kolom [kiri | lebar notch fisik | kanan], hitam polos supaya menyatu dengan notch fisik.
    - Kiri: naga (tinggi notch − 2 pt), lalu 4 tab ikon (Home, Focus, Music, Claude) tanpa kotak: ikon 16 pt di area 32 × 28. Tab aktif berwarna es dengan titik cahaya kecil yang meluncur di bawahnya.
    - Tengah: kosong (kamera). Self-test memeriksa bahwa naga tidak menyentuh area kamera.
    - Kanan: jam 11 pt, selalu dua digit untuk jam dan menit ("01.08").
    - Settings bukan tab. Dibuka lewat klik kanan notch (menu About / Settings… / Quit, membuka jendela Settings) atau ikon menu bar.
    - Fungsi: pindah halaman dengan satu klik dan melihat jam tanpa menutupi apa pun.
2. **Home** (tinggi 132 pt): tiga dial segaris.
    - Kiri, Claude: dial 104 pt dengan persen sesi di skalanya, persen minggu di busur dalam, dan waktu reset di celah bawah. Di sebelahnya titik status, yang sedang dikerjakan ("Editing HomePage.swift", "wyrmwatch is waiting for you", "No session running"), dan "Week n%".
    - Tengah, Focus: dial 132 pt dengan 60 garis untuk satu fase. Berjalan → "Focus n/N", "Break", atau "Timer", waktu, pause/resume, dan Stop. Berhenti → tugas terakhir, durasi yang sedang dipasang, tombol untuk memulainya, dan satu tombol durasi umum lain (25/5 atau 50/10).
    - Kanan, Music: dial cover 104 pt dengan progres lagu di sekelilingnya, lalu judul, artis, dan previous / play-pause / next. Musik mati → lagu terakhir yang diredupkan + "Play".
    - Fungsi: ringkasan tiga hal terpenting (Claude, fokus, musik) dalam satu pandangan, masing-masing dengan satu aksi utama.
3. **Focus** (176 pt): dial timer 176 pt di tengah (keterangan fase, waktu 38 pt, titik sesi, Start atau pause + Stop). Kiri: kolom tugas + chip nama terakhir ("Working on …" saat berjalan) dan daftar Today. Kanan: segmented Pomodoro | Timer, preset 2 × 2, lalu +1/+5 min saat berjalan, stepper Custom, atau Length untuk Timer.
    - Fungsi: menyiapkan, menjalankan, dan meninjau sesi kerja hari ini di satu halaman.
4. **Music** (176 pt): dial cover 176 pt. Skalanya bisa digeser untuk maju/mundur; geseran harus mulai di skala, jadi klik di cover tidak pernah melompatkan lagu. Kiri: judul, artis · album, posisi, shuffle/previous/play-pause/next/repeat (shuffle dan repeat hanya untuk Apple Music). Kanan: playlist library, 7 baris, kalau Music menyediakannya.
    - Fungsi: melihat dan mengendalikan lagu yang sedang diputar dari app mana pun, dan memilih lagu lain dari playlist Apple Music.
5. **Claude** (176 pt): dial limit 176 pt (Session, Week, "resets in …"). Kiri: sesi yang berjalan (klik = Jump; yang menunggu ditandai "?"). Kanan: Recent atau Usage.
    - Fungsi: memantau limit dan semua sesi Claude Code, lalu melompat ke terminal sesi yang butuh perhatian.

Gerak: jarum dial menyapu dari nol saat halaman muncul (`sweep`), kolom menyusul dial (stagger 30 ms, fade + geser 4 pt), kulit naga berputar satu sisik saat pindah tab (`click`), angka besar memakai `contentTransition(.numericText())`, cover memakai `matchedGeometryEffect` antara live dan expanded, tombol scale 0,96 saat ditekan, mengikuti Reduce Motion, dan semua animasi berulang berhenti saat notch tertutup.

Popover menu bar (mode Menu bar) tetap memakai tata letak vertikal 344 pt, dengan kulit naga (diam) di balik headernya.

## Spesifikasi modul

### 1. Pomodoro "Ember" (prioritas tertinggi)

Konsepnya: setiap sesi fokus adalah bara yang dijaga naga. Sisa waktu digambarkan sebagai sumbu silver yang memendek di live, dan sebagai progres 4 pt di halaman Fokus. Semua visual memakai tema hitam-silver dengan naga merah.

Halaman Focus punya dua mode dengan fungsi berbeda:

- **Pomodoro.** Fungsi: kerja fokus yang panjang dan berulang, dengan istirahat yang diatur otomatis.
- **Timer.** Fungsi: satu hitung mundur untuk satu tugas pendek yang bukan sesi fokus (misalnya "Meeting" atau "Masak mi"): sekali jalan, tanpa istirahat, tanpa hitungan sesi.

**Perilaku Pomodoro**

- Preset 25/5, 50/10, 90/15, dan Custom. Custom: fokus 1–180 menit, istirahat 1–60 menit, istirahat panjang 1–60 menit, jumlah sesi per siklus 1–12 (default 4). Istirahat panjang datang setelah sesi terakhir siklus.
- Timer disimpan sebagai `endDate`, bukan hitungan mundur. Tetap akurat walau Mac sleep, dan dipulihkan dari `UserDefaults` setelah app restart.
- Kontrol: mulai, +5 menit, pause/lanjut, lewati, stop (kembali ke mode Atur). Shortcut global opsional (misalnya ⌥⌘P).
- Fungsi kontrol: mulai, +1 dan +5 menit, pause/lanjut, lewati, dan stop memberi kendali penuh tanpa harus mengatur ulang.

**Perilaku Timer**

- Durasi bebas jam:menit:detik: diketik langsung (klik angkanya) atau di-scroll di atas angka. Preset cepat 5, 10, 15, dan 30 menit. Durasi terakhir diingat.
- +1 dan +5 menit saat berjalan.
- Saat habis: alarm (kalau suara aktif), notifikasi (mode menu bar) atau pop "Time's up · <label>", lalu kembali ke setup. Timer tidak dihitung di statistik Pomodoro, tapi menitnya masuk ke riwayat tugas.

**Nama tugas (dua mode)**

- Kolom "What are you working on?" di setup, dengan 5 nama terakhir sebagai chip yang bisa diklik. Fungsi: memberi label pada waktu yang dipakai tanpa mengetik ulang.
- Nama tugas tampil di kartu waktu, di notch live (bergantian dengan waktu tiap 4 detik), dan di pop selesai ("Focus done · Revise chapter 3").
- Bisa diganti saat berjalan: klik namanya di kartu waktu untuk mengedit di tempat.
- **Riwayat hari ini** di kartu Today: tugas + total menit per tugas, terlama di atas. Disimpan lokal (`UserDefaults`, `focus.log`) selama 30 hari. Fokus atau Timer yang dihentikan di tengah jalan tetap dihitung sesuai waktu yang sudah berjalan. Fungsi: melihat ke mana waktu hari ini pergi.
- Saat fokus habis, istirahat **langsung mulai menghitung mundur** sendiri, dihitung dari saat fokus habis (tetap tepat walau Mac sleep atau app ditutup). Kalau istirahat juga sudah lewat, timer kembali ke mode Atur. Fokus berikutnya tetap dimulai manual.
- Di akhir setiap fase berbunyi **alarm singkat** (dua kali tiga bip, ±1,2 detik), kalau suara Pomodoro aktif. Pop "Focus done" menampilkan hitung mundur istirahat dan tombol "Skip break".
- Statistik hari ini: jumlah sesi dan total menit fokus.
- Opsional: Apple Music otomatis di-pause saat istirahat dan diputar lagi saat fokus dimulai.

**Tampilan dan animasi khas**

| Momen | Live (compact) | Animasi |
| --- | --- | --- |
| Mulai fokus | Kiri: wyrm. Kanan: ring fase + sisa waktu `24:59` silver, bergantian dengan nama tugas | Ring memendek sekali per detik |
| Berjalan | Sumbu memendek sesuai sisa waktu | Bara di ujung berkedip pelan (opasitas 0,75–1, siklus 2 detik). Digit berganti dengan `contentTransition(.numericText())` |
| Pause | Sumbu dan angka meredup 40% | Tidak ada animasi berjalan sama sekali |
| 10 detik terakhir | Angka putih terang | Angka sedikit membesar lalu kembali (scale 1 → 1,06 → 1) tiap detik |
| Fokus selesai | Pop "Fokus selesai": naga menyemburkan api (mood `happy`), satu titik sesi menyala. Tombol "Mulai istirahat" dan "Lewati" | Titik bara baru menyala dengan efek scale-in. Haptic `.levelChange` dan suara pendek |
| Istirahat | Naga tidur dengan asap (mood `sleeping`). Sumbu berubah cyan | Asap memakai animasi di `Wyrm.swift` |
| Istirahat selesai | Pop: "Siap fokus lagi?" dengan tombol "Fokus" dan "Nanti" | Naga bangun (transisi dari sleeping ke guarding) |

**Halaman Focus di state expanded**: lihat "Isi state expanded" butir 3.

### 2. Claude Usage

Fungsi: tahu kapan Claude bekerja, kapan menunggu kamu, dan berapa sisa limit, tanpa membuka terminal.

Fitur yang sudah ada dipertahankan semua: limit sesi dan mingguan, forecast, daftar sesi, Jump, Recent, Usage, suara dan notifikasi selesai.

- Live: slot maskot (atau titik status kalau belum ada maskot): merah berdenyut saat Claude bekerja, putih saat Claude menunggu kamu, plus ring limit sesi.
- **Status `waiting`**: Claude Code menulis `status: "waiting"` di file sesi saat menunggu izin atau jawaban. Status ini tidak dianggap "selesai" (sebelumnya memicu pop "finished" yang salah). Yang dianggap selesai hanya perubahan busy → idle.
- **Aktivitas**: alat terakhir yang dipakai Claude dibaca dari ±200 KB terakhir transkrip `~/.claude/projects/<cwd>/<session>.jsonl`, tanpa membaca seluruh file. Pembacaan dilakukan di latar, maksimal tiap 2 detik per sesi, dan hanya untuk sesi yang busy atau waiting.
- Warna mengikuti level: silver sampai 90%, merah `#E5322B` di atas 90%. Di atas 90% ring berdenyut sekali setiap 4 detik, tidak terus-menerus.
- Pop "sesi selesai" dengan tombol Jump tetap ada.
- Batas peringatan 80% bisa diatur, seperti sekarang.

### 3. Apple Music

**Soal daftar lagu: bisa, dengan batasan.** Lewat AppleScript ke Music.app, app bisa membaca playlist atau album yang sedang diputar (`current playlist`): judul, artis, dan durasi setiap lagunya. App juga bisa memutar lagu tertentu dari daftar itu. Yang tidak bisa dibaca adalah antrean *Up Next* (lagu yang ditambahkan lewat "Play Next"). Selain itu, saat memutar stasiun radio atau lagu katalog Apple Music yang belum ditambahkan ke library, `current playlist` bisa kosong. Perilaku ini harus diuji di awal pengerjaan modul ini.

Fungsi: melihat dan mengendalikan musik tanpa pindah app.

**Sumber lagu**

- **Apple Music**: notifikasi sistem `com.apple.Music.playerInfo` + AppleScript (playlist, favorit, shuffle, repeat), seperti sebelumnya.
- **Spotify dan YouTube Music** (pemutar lain, termasuk video YouTube dan Podcasts, sengaja tidak ditampilkan): [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) v0.7.7 (BSD 3-Clause, di-vendor di `Vendor/mediaremote-adapter`). Sejak macOS 15.4 hanya proses bertanda tangan Apple yang boleh membaca now playing, jadi adapter berjalan di dalam `/usr/bin/perl` dan mengalirkan baris JSON (`stream --debounce=100`). Yang dibaca: judul, artis, album, durasi, posisi, status putar, cover, dan app sumbernya. Kontrolnya: play/pause, next, previous, seek. Tidak perlu izin sistem. Daftar lagu, favorit, shuffle, dan repeat tidak tersedia untuk sumber ini, jadi tombolnya disembunyikan.
- Yang ditampilkan selain Apple Music hanya Spotify, app desktop YouTube Music, dan tab browser yang medianya punya **nama album**. Browser hanya memberi tahu "Chrome sedang memutar", bukan situsnya; lagu YouTube Music membawa album, video YouTube tidak. Batasannya: item YouTube Music tanpa album (video musik, unggahan) juga tidak tampil.
- Kalau app dibangun tanpa CMake (adapter tidak ada), hanya Apple Music yang terbaca.

**Perilaku**

- Live: cover album kecil (20 pt) di kiri, visualizer 4 batang di kanan.
- Pop saat lagu berganti: cover, judul, dan artis selama 2,5 detik (bisa dimatikan).
- Kontrol pemutar ada di Home (previous, play/pause, next, progress yang bisa digeser).
- **Halaman Musik**: cover 152 pt + kartu info, dan playlist (judul | durasi) di bawahnya. Fungsi playlist: memilih lagu lain dari playlist Apple Music yang sedang diputar.
    - Lagu yang sedang diputar berwarna putih (lainnya abu) dan otomatis di-scroll ke tengah.
    - Klik lagu untuk langsung memutarnya.
    - Ditampilkan 50 lagu di sekitar lagu aktif, sisanya dimuat saat di-scroll (`LazyVStack`).
    - Kalau daftar tidak tersedia (radio, lagu katalog di luar library), tampilkan teks "Daftar lagu tidak tersedia untuk sumber ini."
- Cover memakai `matchedGeometryEffect` antara live dan Home.
- **Lagu streaming** (di luar library): Music tidak memberi daftar lagu atau antrean, dan lagu katalog tidak bisa diputar langsung oleh app lain (lihat PROGRESS.md). Karena itu daftar Album / Top songs / Recent dari iTunes Search API **dihapus**. Tab Music hanya menampilkan playlist library saat tersedia. App tidak lagi mengirim data apa pun ke iTunes Search API.
- Di popover menu bar tetap ada kartu Now Playing (cover 56 pt) dengan panel daftar lagu yang bergeser saat hover 400 ms.

**Cara kerja yang hemat**

- Perubahan lagu dan play/pause dideteksi lewat notifikasi sistem `com.apple.Music.playerInfo` (DistributedNotificationCenter), bukan polling.
- Posisi lagu dibaca sekali saat panel dibuka, lalu dihitung sendiri di app. Tidak ada AppleScript setiap detik.
- Daftar lagu diambil dengan satu perintah AppleScript sekaligus (semua nama, artis, durasi), dan hanya diambil ulang saat playlist berganti.
- Cover diambil dari `artwork 1 of current track`, di-cache per lagu.
- Warna dominan cover dihitung sekali per lagu (gambar diperkecil ke 8×8 piksel), lalu dipakai untuk aksen tipis di kartu.

### 4. Info dasar

- Fungsi: tahu kapan acara berikutnya dimulai tanpa membuka Kalender.
- InfoModule hanya untuk **acara kalender berikutnya** (dalam 24 jam, bukan acara seharian), lewat EventKit. Kalau izin ditolak, tidak ada yang tampil.
- Tanggal dan jam bagian dari header ("Min 1 Nov · 18.52"), diperbarui sekali per menit. Acara berikutnya tampil sebagai tooltip di tanggal.
- Baterai dan pop "Charging" dihapus.

### 5. Maskot dan tema

- **Maskot**: naga lama (`Views/Dragon.swift` dan ikon game-icons.net) dihapus. Penggantinya adalah slot `WyrmSlot(state:look:)` di celah tengah header dan di kiri notch live. Fungsi: menunjukkan status Claude sekilas (tidur, mengintip, bekerja, menunggu, selesai) tanpa teks.
    - State: `hidden`, `peek`, `working`, `alert`, `done`, `sleep`. Pemetaan: user idle lama (> 5 menit) → sleep, Claude busy → working, Claude menunggu input → alert, sesi selesai → done, selain itu peek.
    - Maskotnya **naga sprite**: "Dragon - Fully Animated" oleh Cethiel (OpenGameArt, CC0). Sprite sheet per animasi ada di `Resources/Dragon/` + `dragon.json` (30 fps, tinggi 96 px, total ±1,1 MB), dibuat oleh `scripts/make-dragon-atlas.py`. Skrip itu mewarnainya: sisik di gradasi biru tengah malam sampai biru elektrik, perut, tanduk, dan cakar biru es, mata biru menyala, dan api dari "Lots of game effects" (Soluna Software, CC0) jadi biru. Sejak 31 Des 2026 ia juga lebih terang dengan tepi atas pucat (cahaya bulan), supaya terbaca di hitam pekat pada 22 pt. Naga kartun sempat dicoba hari yang sama dan ditolak (lihat `docs/MASCOT.md`).
    - Animasi per state: peek → Idle, working → Walking, alert → Idle Battle, done → Attack 1 dengan semburan api biru (sekali, lalu Idle), sesekali saat peek → Attack 2 (berdiri lalu menerkam), sleep → rebah (akhir animasi Death) lalu bernapas pelan, bangun → rebah diputar mundur.
    - `DragonSpriteView`: satu `CALayer`, frame berganti lewat `CAKeyframeAnimation` pada `contentsRect` (dikerjakan render server, tanpa redraw SwiftUI per frame). Pindah state dengan crossfade 150 ms. Saat notch tertutup atau Reduce Motion aktif: satu frame diam, tanpa animasi.
    - Naga tidak lagi menoleh ke kursor (sprite tidak bisa), jadi pelacakan kursor 15 fps di header dihapus. RiveRuntime dilepas dari app.
    - Kredit pembuat ada di README dan panel About (klik kanan notch → About Wyrmwatch).
- **Tiga elemen khas** (hanya tiga):
    1. **Kulit naga** (`Views/HideView.swift`, `Sources/Guilloche`): latar notch terbuka, pop, dan header popover. Sisik berlunas diukir seperti guilloché pada dial jam, memancar dari kamera (84 sisik per putaran, makin besar ke luar), biru tengah malam yang terbakar ke hitam di tepinya. Dihitung sekali di kode saat app mulai (±0,1 detik, tanpa file gambar), lalu Core Animation yang menggerakkan cahayanya. Setiap cahaya punya arti: pointer adalah lampu (sisik menyala dari arah pointer), satu gelombang keluar dari kamera saat notch terbuka dan saat sesi selesai, napas pelan selama Claude bekerja, dan kulit berputar satu sisik tiap pindah tab seperti bezel. Di pop ia redup supaya teks terbaca. Saat notch tidak terbuka, status Claude tetap tampil sebagai **Ember Edge**: garis 1,5 pt di tepi bawah, biru dengan cahaya yang bergerak saat bekerja, putih berdenyut saat menunggu, tidak ada saat idle.
    2. **Wyrm**: maskot di kiri header dan di kiri notch live (lihat Maskot). State sleep / peek / working / alert / done.
    3. **Dial** (`Views/Dial.swift`): semua yang diukur (limit, waktu, lagu) adalah sub-dial kronograf yang tenggelam di kulitnya: 48–60 garis yang menyala seperti ekor komet sampai ke jarum putih, dengan nilai kedua sebagai busur tipis di dalamnya. Di notch live versinya 13 pt (cincin + jarum). Yang tersisa sebagai bar hanya limit di popover.
- **Desain Calibre** (31 Des 2026, menggantikan Midnight atas permintaan pengguna: referensi lebih banyak, sebagus mungkin, "jangan terlihat plain, unik tapi ga norak"). Gagasannya datang dari nama app: *Wyrm* + *watch*. Notch yang terbuka adalah **dial jam yang dipotong dari kulit naga, dengan kamera sebagai porosnya**. Referensi dan yang diambil:
    - Guilloché sisik yang memancar: [Schwarz Etienne Roma Synergy × Kari Voutilainen](https://escapementmagazine.com/articles/schwarz-etienne-roma-synergy-by-kari-voutilainen-part-two/), [Zenith Calibre 135](https://www.fratellowatches.com/zenith-calibre-135-observatoire-limited-edition/), [Atelier Wen Perception](https://mvswatches.com/atelier-wen-guilloche-master-cheng/).
    - Biru yang terbakar ke hitam di tepi (fumé): [H. Moser & Cie. Funky Blue](https://monochrome-watches.com/h-moser-cie-endeavour-centre-seconds-concept-funky-blue/). Tekstur yang hanya muncul kalau kena cahaya: [Grand Seiko SLGW007](https://timeandtidewatches.com/grand-seiko-slgw007-watch-review/).
    - Sisik naga sebagai motif mewah, bukan gambar naga: [Fauré Le Page "Écailles"](https://faurelepage.com/pages/savoir-faire).
    - Instrumen sebagai kerajinan jam: [Bugatti Tourbillon](https://newsroom.bugatti.com/press-releases/haute-horlogerie-to-the-bugatti-tourbillon). Permukaan yang menangkap cahaya mengikuti gerak pengguna: [kartu Apple Cash](https://www.cultofmac.com/news/apple-pay-cash-shows-apple-hasnt-lost-attention-detail). Utilitas kecil yang berani berkarakter: [(Not Boring)](https://developer.apple.com/news/?id=9ab1g4r3) dan [Apple Design Awards 2026](https://www.apple.com/newsroom/2026/06/apple-reveals-winners-of-the-2026-apple-design-awards/).
    - Pembanding yang sengaja tidak ditiru, kotak hitam polos: [Vibe Island](https://vibeisland.app/), [NotchNook](https://www.macstories.net/reviews/notchnook-and-mediamate-two-apps-to-add-a-dynamic-island-to-the-mac/).
- **Penjaga supaya tidak norak**: satu motif, satu sumber cahaya, satu aksen. Sisik hanya ada di kulit (tidak di tombol, dial, atau daftar). Saat diam ia gelap; terangnya sesaat dan selalu ada sebabnya. Teks di atas kulit diberi halo hitam (`onHide()`), dan semua angka utama duduk di sumur gelap.
- **Tema** (`Views/Theme.swift`, `Views/Design.swift`): bg `#000`; sumur dial dan daftar `#02040A` → `#070D1C` dengan tepi bawah yang menangkap cahaya; teks `#F1F5FD`, sekunder `#9AA7C2`, redup `#6C789A`; es `#DCE8FF` untuk jarum dan tab aktif; biru lembut `#9EC0FF` untuk garis dan ikon. Aksen biru elektrik `#4F8CFF` untuk yang sedang berjalan. Aksi utama tiap halaman (play, Start, Jump) berupa es yang dipoles, putih → `#B9D1FF`, dengan teks navy. Satu warna hangat, coral `#FF7A66`, hanya untuk usage ≥ 90 % (≥ 80 % di notch live) dan limit yang akan habis. Jendela Settings memakai biru yang sama dalam isi solid (`SettingsPalette`).
- Radius: sumur 16, tombol 11, preset 12, tab 9; dial, cover, dan tombol musik bulat; kontrol yang radiusnya setengah tinggi digambar sebagai kapsul biasa.
- **Tipografi**: hanya 5 ukuran (11 label, 13 isi, 16 judul, 28 dan 38 angka utama), regular dan semibold, `monospacedDigit` untuk angka, satu elemen utama (terbesar) per blok. Angka utama memakai SF Expanded (lebar seperti angka dial), sisanya SF. (Settings memakai ukuran sistemnya sendiri.)
- **Grid 4 pt** untuk semua padding, gap, dan ukuran di notch dan popover.
- **Tanpa "AI slop"**: gradasi hanya di kulit, sumur, dan tombol utama; cahaya hanya untuk yang sedang berjalan, yang dipilih, dan pointer; tidak ada emoji, ikon berwarna, ungu, glass tebal, teks dekoratif atau tagline di UI, maupun elemen pengisi. Setiap animasi harus punya alasan. Hasil kritik ada di `docs/DESIGN-REVIEW.md`.
- **Ikon app**: mata naga yang juga jam. Pupil celahnya berdiri di jam 12 di dalam skala 60 menit, dikelilingi kulit yang sama (32 sisik per putaran, supaya terbaca di 64 px). Digambar oleh binary lewat `--render-icon`.

## Notch virtual di monitor eksternal

Fungsi: monitor eksternal mendapat notch yang sama dengan layar MacBook.

Di layar tanpa notch, app menggambar notch virtual: bentuk hitam yang sama, ditempel di tengah atas layar, dengan semua state dan animasi yang sama. Mode menu bar tetap ada sebagai pilihan.

- Ukuran notch virtual: 185 × tinggi menu bar layar itu (`screen.frame.maxY - screen.visibleFrame.maxY`, biasanya 24–25 pt). Angka 185 pt sama dengan nilai default `NotchModel`.
- Di state closed, notch virtual tampil sebagai pil hitam kecil 120 × 6 pt supaya tidak menutupi menu bar. Saat di-hover, pil berubah ke ukuran penuh dengan kurva open yang sama.
- `show(on:)` saat ini berhenti kalau `notchSize` kosong. Ini diganti dengan `notchSize ?? virtualNotchSize(for: screen)`.
- `DisplayMode` mendapat pilihan baru:

| Pilihan | Layar MacBook | Monitor eksternal |
| --- | --- | --- |
| Auto (default baru) | Notch asli | Notch virtual di layar utama |
| Notch | Notch asli | Tidak tampil |
| Menu bar | Menu bar | Menu bar |
| Semua layar | Notch asli | Notch virtual di setiap layar |

- Untuk "Semua layar", cukup satu `NotchModel` yang dibagi, dengan satu panel per layar. Hanya panel di layar tempat kursor berada yang boleh expanded.
- Saat layar mati atau dicabut, panel layar itu ditutup dan dibuang, bukan sekadar disembunyikan.
- Saat ada app fullscreen di layar itu, notch virtual disembunyikan, kecuali Pomodoro sedang berjalan (sumbunya tetap tampil kecil).

## Animasi dan performa

Prinsipnya: membuka pelan dan sedikit memantul, menutup cepat dan tenang, dan tidak ada yang bergerak kalau tidak ada yang berubah. Semua modul wajib memakai token motion di bawah, tidak boleh membuat kurva sendiri.

**Token motion** (`Motion` di `Theme.swift`)

| Token | Nilai | Dipakai untuk |
| --- | --- | --- |
| `open` | spring(response 0.46, damping 0.8) | Notch membesar ke live, pop, expanded |
| `close` | spring(response 0.36, damping 1.0) | Notch mengecil |
| `contentIn` | easeOut 0.32 detik, delay 0.07 | Isi muncul setelah bentuk mulai membesar |
| `contentOut` | easeIn 0.14 detik | Isi hilang sebelum bentuk mengecil |
| `smooth` | smooth 0.28 detik | Perubahan nilai (ring, progress, warna) |
| `quick` | snappy 0.18 detik | Hover tombol, tekan |
| `slide` | spring(response 0.4, damping 0.86) | Panel daftar lagu di popover menu bar |
| `resize` | spring(response 0.45, damping 0.8) | Tinggi notch mengikuti isi tab, kapsul tab meluncur |
| `page` | easeOut 0.22 detik | Isi tab berganti (fade + geser 5 pt) |
| `sweep` | smooth 0.75 detik, delay 0.06 | Jarum dial menyapu dari nol saat halaman muncul |
| `wave` | easeOut 1.15 detik | Gelombang cahaya di kulit: notch terbuka, sesi selesai |
| `breath` + `breathRest` | easeOut 2.8 detik + jeda 1.4 | Napas kulit selama Claude bekerja |
| `lamp` | easeOut 0.3 detik | Cahaya pointer menyala dan padam |
| `click` | spring(durasi 0.42, bounce 0.24) | Kulit berputar satu sisik per tab |

**Koreografi per transisi**

- Closed → live: bentuk melebar dengan `open`. Isi kiri dan kanan fade-in 0,25 detik setelah 0,1 detik.
- Live → expanded: bentuk membesar dengan `open`. Isi turun dari offset −10 pt dan scale 0,94 ke 1 dengan `contentIn`.
- Expanded → closed: isi hilang dengan `contentOut`, baru bentuk mengecil dengan `close`.
- Ganti modul di live (misalnya musik ke Pomodoro): isi lama fade-out dan geser 6 pt ke atas, isi baru masuk dari bawah. Lebar notch tidak berubah, jadi tidak ada lompatan.
- Ganti lagu: cover lama crossfade ke cover baru dalam ±0,3 detik (`smooth`).
- Ganti tab di expanded: isi lama fade, isi baru masuk dengan fade + geser 5 pt (`page`). Tinggi notch mengikuti isi baru dengan `resize`, dan kapsul tab meluncur dengan `resize`.
- Cover: `matchedGeometryEffect` antara cover kecil di live dan cover 96 pt di Home.
- Mode Atur ↔ Jalan di halaman Fokus: fade + geser 5 pt.
- Live dengan Pomodoro dan musik aktif: bergantian tiap 6 detik (fade + geser 6 pt).

**Aturan supaya tetap ringan**

1. Window tidak pernah di-resize. Yang dianimasikan hanya `NotchShape` di dalam window berukuran tetap (sudah begitu sekarang, pertahankan).
2. Animasi berulang (visualizer, bara berkedip, naga) hanya berjalan saat terlihat. Saat notch closed atau layar sleep, semuanya berhenti total lewat `environment(\.animationsPaused)`. Panel expanded hanya dibangun saat notch terbuka.
3. Animasi berulang (visualizer, titik kerja, Ember Edge, wyrm, napas kulit) memakai Core Animation, jadi app tidak menggambar ulang per frame. Maksimal 30 fps untuk dekorasi.
4. Timer Pomodoro memperbarui angka dengan `TimelineView(.periodic(by: 1))`, sekali per detik.
5. Tidak ada blur, shadow, atau gradient yang ikut dianimasikan. Satu pengecualian: topeng cahaya di `HideView`, yang hanya diskalakan, digeser, dan dipudarkan oleh Core Animation di atas gambar yang sudah jadi.
6. Visualizer musik adalah animasi dekoratif, bukan analisis audio asli. Itu sengaja, karena membaca audio sistem butuh izin rekam layar dan berat.
7. Pointer tracking 30 Hz hanya saat expanded, dan dari situ juga cahaya pointer di kulit. Saat closed cukup event monitor.
8. Ikuti Reduce Motion: spring diganti fade 0,2 detik, dan animasi berulang dimatikan. Fungsi: menghormati pengaturan aksesibilitas sistem.

**Anggaran performa (diukur di M2, Activity Monitor dan Instruments)**

| Kondisi | CPU | Memori |
| --- | --- | --- |
| Closed, tidak ada modul aktif | < 0,5% | < 80 MB |
| Live (Pomodoro atau musik) | < 2% | < 90 MB |
| Expanded, animasi berjalan | < 5% | < 120 MB |
| Transisi buka/tutup | Tidak ada frame drop di 120 Hz ProMotion | - |

## Settings, arsitektur, dan izin

**Settings** (jendela sendiri, dibuka lewat klik kanan notch atau ikon menu bar; tidak diubah di revisi desain ini). Fungsi: mengatur tampilan, modul, dan perilaku tanpa memenuhi notch.

| Tab | Pengaturan |
| --- | --- |
| Display | Mode tampil (Auto, Notch, Menu bar, Semua layar), buka saat hover atau klik saja |
| Modul | Aktif/nonaktif per modul, urutan prioritas (bisa di-drag) |
| Pomodoro | Durasi fokus, istirahat pendek dan panjang, suara, haptic, sinkron dengan Apple Music |
| Music | Pop saat ganti lagu, tampilkan daftar lagu saat hover |
| Claude | Batas peringatan, suara selesai, notifikasi (sudah ada) |
| System | Open at login, Reduce Motion paksa, Quit (sudah ada) |

**Struktur folder baru**

```
Sources/Wyrmwatch/
  App/            entry point, AppModels, DisplayMode, StatusItem
  Notch/          NotchWindow, NotchView, NotchShape, VirtualNotch, ExpandedPanel (header + halaman)
  Core/           NotchModule (protokol), ModuleRegistry, PriorityResolver, PopQueue
  Modules/
    Claude/       semua file Claude yang sekarang + ClaudeModule
    Pomodoro/     PomodoroTimer, PomodoroModule, FocusPage, EmberViews (PomodoroDigits, EmberDots)
    Music/        MusicBridge (AppleScript), NowPlayingAdapter (mediaremote-adapter), MusicModule, MusicPage, PlaylistPanel, ArtworkCache
    Info/         CalendarSource, InfoModule
  Views/          Theme (Palette, Motion), HideView (kulit naga), Dial, Design (sumur, tombol), WyrmSlot, DragonSpriteView, CoreAnimationViews (Ember Edge), komponen bersama
Sources/Guilloche/  HideTexture: pola sisik yang dihitung per piksel. Target sendiri supaya tetap dioptimasi di build debug
Resources/
  Dragon/         sprite sheet naga + dragon.json
Vendor/
  mediaremote-adapter/   v0.7.7, BSD 3-Clause, dibangun oleh build-app.sh
```

**Kontrak modul**

```swift
@MainActor
protocol NotchModule: ObservableObject {
    var id: String { get }
    /// nil = tidak aktif; makin kecil makin diprioritaskan
    var livePriority: Int? { get }
    func liveLeading() -> AnyView
    func liveTrailing() -> AnyView
    func expandedCard() -> AnyView?
    /// event sesaat yang minta pop
    var pops: AsyncStream<NotchPop> { get }
    func setVisible(_ visible: Bool) // untuk menghentikan animasi
}
```

`PriorityResolver` memilih modul aktif dengan `livePriority` terkecil. `NotchModel.state` tidak lagi menerima `busy: Bool`, tapi membaca hasil resolver.

**Izin dan privasi**

| Izin | Untuk | Kalau ditolak |
| --- | --- | --- |
| Automation → Music | Membaca lagu dan daftar putar, kontrol pemutar | Modul Music menampilkan tombol "Give access" yang membuka System Settings |
| (tidak ada) | Pemutar lain lewat mediaremote-adapter | - |
| Automation → Terminal/iTerm2 | Jump ke sesi (sudah ada) | Seperti sekarang |
| Kalender | Acara berikutnya | Baris kalender disembunyikan |
| Notifikasi | Pomodoro dan Claude selesai | Hanya pop dan suara |
| Keychain | Token Claude Code (sudah ada) | Seperti sekarang |

Tambahkan `NSAppleEventsUsageDescription` dan `NSCalendarsFullAccessUsageDescription` di `Info.plist` lewat `build-app.sh`. Bundle ID `com.saidilhalim.wyrmwatch`. Setelah rename, macOS meminta izin Music, Kalender, dan akses Keychain sekali lagi. Pengaturan lama dari `com.saidilhalim.claudeusage` disalin otomatis saat pertama kali jalan. Data yang dikirim ke luar hanya request limit Claude. Riwayat tugas hanya disimpan di Mac ini.

## Alur kerja Git

Semua pengembangan dilakukan di branch terpisah, di-commit otomatis per langkah, dan tanpa atribusi Claude.

- **Branch:** kerja di branch pendek per fitur dari `main`. Setelah `swift build` dan `--selftest` lulus, branch di-merge ke `main` dan di-push. (Milestone 1–6 sebelumnya berjalan di `feat/notch-hub`, yang sudah di-merge ke `main`.)
- **Auto commit:** setiap satu langkah selesai dan `swift build` lulus, perubahan langsung di-commit dengan format Conventional Commits (`feat:`, `refactor:`, `fix:`, `docs:`).
- **Tanpa atribusi Claude:** commit dan PR tidak memuat `Co-Authored-By: Claude`, link sesi, maupun "Generated with Claude Code". Author commit adalah akun GitHub pemilik repo.
- **Ganti nama repo:** dilakukan lewat GitHub → Settings → General → Repository name. GitHub otomatis mengalihkan URL lama. Setelah itu jalankan `git remote set-url origin <url-baru>` di clone lokal, lalu perbarui URL clone di `README.md`.

## Milestone, kriteria penerimaan, dan risiko

**Milestone** (berurutan, masing-masing bisa dirilis sendiri)

1. **Refactor ke modul.** Protokol `NotchModule`, `PriorityResolver`, dan `PopQueue`. Claude dipindah menjadi modul pertama. Hasil akhir: app terlihat dan berperilaku persis seperti sekarang, dan `--selftest` tetap lulus.
2. **Notch virtual.** Monitor eksternal mendapat notch virtual, plus pilihan baru di `DisplayMode`.
3. **Pomodoro Ember.** Timer, sumbu, bara, mood naga, pop selesai, dan statistik harian.
4. **Apple Music.** Now playing, kontrol, pop ganti lagu, lalu panel daftar lagu.
5. **Info dasar.** Jam dan acara kalender berikutnya (baterai dan pop charger dihapus setelah revisi desain).
6. **Polishing dan rename.** Reduce Motion, Settings lengkap, pengukuran performa, ganti nama app (akhirnya menjadi Wyrmwatch) (target, executable, bundle identifier, ikon, README).

**Kriteria penerimaan**

- [ ] Semua fitur Claude yang sekarang tetap berfungsi setelah refactor
- [ ] `--selftest` diperluas: setiap state setiap modul, di notch asli dan notch virtual (`scripts/selftest.sh` menjalankan semua bagiannya bersamaan)
- [ ] Panel expanded selebar 600 pt di semua tab, tingginya mengikuti isi tab, window tidak pernah di-resize (dicek di self-test)
- [ ] Tidak ada view yang overlap di setiap tab, di notch asli dan virtual (self-test membandingkan frame)
- [ ] Mode Atur dan Jalan di halaman Fokus: +5 mnt menambah 5 menit, Stop kembali ke Atur, jumlah sesi menentukan kapan istirahat panjang
- [ ] Timer Pomodoro meleset kurang dari 1 detik setelah Mac sleep 10 menit
- [ ] Ganti lagu di Music.app terlihat di notch dalam waktu kurang dari 0,5 detik
- [ ] Klik lagu di daftar langsung memutar lagu itu
- [ ] Colok/cabut monitor tidak membuat notch hilang atau dobel
- [ ] Anggaran CPU dan memori di bagian Animasi dan performa terpenuhi
- [ ] Dengan Reduce Motion aktif, tidak ada animasi berulang

**Risiko**

| Risiko | Dampak | Mitigasi |
| --- | --- | --- |
| `current playlist` kosong untuk radio atau lagu katalog di luar library | Daftar lagu tidak muncul | Tampilkan pesan yang jelas. Uji di awal milestone 4 sebelum membangun UI daftar |
| AppleScript ke Music lambat untuk playlist besar (ribuan lagu) | Panel terasa lag | Ambil semua kolom dalam satu perintah, di background thread, dan batasi jendela 50 lagu |
| Endpoint limit Claude tidak resmi | Data limit hilang | Sudah ditangani: app memberi tahu dan fitur lain tetap jalan |
| Notch virtual menutupi menu app di monitor sempit | Mengganggu kerja | Pil 120 × 6 pt saat closed, dan opsi mematikan notch virtual per layar |
| Animasi berulang lupa dihentikan | Baterai boros | Satu flag `animationsPaused` terpusat, dicek di self-test |

**Pertanyaan terbuka**

- Orca juga punya notch dengan usage Claude, jadi fiturnya dobel. Pilihannya: matikan modul Claude di Settings, buat Wyrmwatch diam saat Orca berjalan, atau hapus modulnya.
    - **Belum diputuskan** pengguna; tidak ada yang diubah.
- Tombol cepat di Home dan popover: preset tetap (25/5, 50/10) atau durasi yang dipasang?
    - Keputusan (31 Des 2026): tombol utama memulai durasi yang sedang dipasang, yaitu yang tampil di dial; tombol kedua satu preset umum yang lain.
- Apakah sinkron Pomodoro dengan Apple Music aktif secara default?
    - Keputusan sementara: **nonaktif** secara default, bisa diaktifkan di Settings → Pomodoro.
- Shortcut global untuk Pomodoro: perlu di versi pertama atau nanti?
    - Keputusan sementara: **ditunda**, tidak masuk versi pertama.
- Mode Auto saat MacBook tersambung ke monitor eksternal: notch di layar MacBook, di layar utama, atau keduanya?
    - Keputusan sementara: **satu notch di layar yang memegang menu bar** (`NSScreen.screens.first`). Notch asli kalau layar itu punya notch, notch virtual kalau tidak. "Semua layar" untuk notch di setiap layar.
- Pop saat mode "Semua layar": di layar mana?
    - Keputusan sementara: pop tampil di semua panel; expanded hanya di layar tempat kursor berada.
- Bahasa teks UI: PRD memakai contoh teks berbahasa Indonesia, sedangkan UI awal berbahasa Inggris.
    - Keputusan akhir: **seluruh UI berbahasa Inggris** ("Classic 25/5", "Deep 50/10", "Start", "Focus n/N", "+5 min", "Skip", "Focus done", "Play music").
- Preset "Custom" Pomodoro: di mana durasinya diatur?
    - Keputusan: di halaman Focus (Custom membuka stepper fokus, istirahat, istirahat panjang, dan jumlah sesi).
- Setelah satu fase selesai, apakah fase berikutnya mulai otomatis?
    - Keputusan sementara: **tidak**. Fase berikutnya disiapkan, dan pop memberi tombol untuk memulainya.
- Di mana Settings dibuka di notch?
    - Keputusan: lewat klik kanan notch dan ikon menu bar, bukan tab. Tidak diubah.
- Acara kalender berikutnya tidak punya tempat di header baru ("naga + tanggal · jam").
    - Keputusan sementara: tampil sebagai tooltip di tanggal. Perlu diputuskan apakah butuh baris sendiri.
- Kalimat terpotong di permintaan ("jangan lupa iunutk …"): ditafsirkan sebagai "jangan lupa untuk ikon app", jadi ikon app kini naga merah.
- Nama app: **Wyrmwatch** (keputusan 5 Nov 2026), menggantikan rencana "Notchwyrm". Nama app tidak memakai kata "Claude".
- mediaremote-adapter sebagai sumber utama: apakah Apple Music juga dibaca lewat adapter?
    - Keputusan: adapter dipakai untuk semua pemutar selain Apple Music. Apple Music tetap lewat notifikasi + AppleScript karena hanya jalur itu yang memberi playlist, favorit, shuffle, dan repeat, dan notifikasinya sudah instan. Kalau adapter tidak ada atau berhenti, app tetap jalan dengan Apple Music saja.
- Preset di halaman Focus tetap terlihat saat timer berjalan, jadi klik preset memulai ulang. Keputusan sementara: dibiarkan (satu klik untuk ganti rencana); perlu diuji manual.
- Maskot di tengah header tertutup kamera di notch fisik. Keputusan (16 Nov 2026): naga pindah ke kiri header, berdiri di garis tanah.
- Naga tidak punya animasi api, tidur, dan bangun di versi CC0. Keputusan: "done" memakai Attack 1 dengan api dari efek CC0 terpisah yang ditempel di moncongnya, tidur memakai akhir animasi Death, bangun memakai animasi yang sama diputar mundur. Versi HD berbayar dari pembuatnya punya Roar, Sleeping, dan Waking Up kalau nanti diinginkan.
- Panel About hanya bisa dibuka dari klik kanan notch. Di mode Menu bar belum ada jalan ke About, karena Settings tidak boleh diubah di revisi ini.
- RiveRuntime dilepas (app turun ±14 MB) karena maskot sekarang sprite. Kalau nanti pindah ke maskot Rive, dependensinya perlu ditambahkan lagi.
- Command Line Tools 27.2 (tanpa Xcode) gagal membangun app dengan SDK 27.2 ("plugin for module 'SwiftUIMacros' not found"). Keputusan sementara: `build-app.sh` memakai SDK macOS 26 dalam kondisi itu. Untuk `swift build` langsung: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk swift build`.
- Naga yang lebih detail (CraftPix "2D Game Dragon Sprite", naga bersayap lukisan dengan terbang dan sembur api) berbayar ($0,55) dan lisensinya melarang redistribusi aset, padahal sprite disimpan di repo. Belum dipakai; kalau mau, perlu dibeli dan sprite-nya dikeluarkan dari git.
- Settings tampil dengan desain lama, juga saat dibuka di dalam popover menu bar, karena Settings tidak boleh diubah di revisi ini.
- Riwayat tugas: tugas tanpa nama dicatat sebagai "No task". Fokus yang dihentikan di bawah 30 detik tidak dicatat.
