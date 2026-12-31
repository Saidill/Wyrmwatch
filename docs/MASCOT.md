# Maskot: naga animasi

16 November 2026. Empat kandidat diunduh tanpa login ke `~/Downloads/wyrmwatch-dragons/` (file asli tidak di-commit), dirender di ukuran notch (24 dan 48 px) dan 96 px di atas hitam, lalu dilihat.

![Kandidat pada 24, 48 dan 96 px](mascot/candidates.png)

## Pilihan: "Dragon - Fully Animated" oleh Cethiel (CC0)

https://opengameart.org/content/dragon-fully-animated

Alasannya, menurut urutan kriteria:

1. **Gerakan.** Satu-satunya kandidat dengan animasi yang benar-benar halus: 62–301 frame per animasi pada 60 fps (render 3D). Tiga kandidat lain punya 2–4 frame per gerakan, atau bukan animasi karakter.
2. **Terbaca di 24–48 px.** Siluetnya (leher, tanduk, duri punggung, ekor panjang) tetap jelas di 24 px. Render aslinya terlalu gelap untuk notch hitam, jadi saat dipaketkan dicerahkan sedikit (gamma 0,75, gain 1,15). Bentuk dan warnanya tidak diubah.
3. **Pemetaan state.** Idle, Idle Battle, Walking, Attack, Hurt dan Death cukup untuk semua state (tabel di bawah). Yang tidak ada: api. "Done" memakai gerakan berdiri lalu menerkam.
4. **Gaya.** Dark fantasy, tidak kekanak-kanakan: sisik cokelat abu, perut warna tulang, duri abu kebiruan, mata kuning amber.

Kekurangannya, apa adanya:

- Tidak ada animasi tidur, bangun, atau mengaum di versi gratis (itu ada di versi HD berbayar di Patreon pembuatnya). Tidur dibuat dari akhir animasi Death (naga rebah lalu diam) dan bangun dari animasi yang sama diputar mundur. Di 24 px ini terbaca sebagai "rebah", tapi tetap animasi mati, bukan tidur.
- Tidak ada api. Kalau api wajib, yang punya hanya kandidat b, dengan 3 frame yang kaku.
- Bentuknya lebar (1,8 : 1). Di notch live ia 43 × 24 pt, dan di header sekarang hanya ±20 pt tinggi karena dibatasi tinggi notch.

## Perbandingan

| | a. Cethiel | b. Magicae Games | c. Rive "dragon animations" | d. 3 Dragon Animation Pack |
| --- | --- | --- | --- | --- |
| Sumber | [OpenGameArt](https://opengameart.org/content/dragon-fully-animated) | [itch.io](https://magicae-games.itch.io/free-pixel-art-dragons) | [Rive Community](https://rive.app/community/files/8743-16725-dragon-animations/) | [OpenGameArt](https://opengameart.org/node/132480) |
| Lisensi | CC0 | Bebas komersial dan boleh diubah, tidak boleh dijual ulang | CC BY 4.0 (ahmada-PHPFG) | CC0 |
| Unduh tanpa login | Ya (zip 133 MB) | Ya (bayar seikhlasnya, bisa 0) | Ya (file `.riv` 63 KB) | Ya |
| Format | PNG per frame, 725 × 445 | Satu sheet 1360 × 512, sel ±113 × 64 | Rive, 1 artboard, 9 animasi | PNG per frame |
| 1. Gerakan | **60 fps, 62–301 frame per animasi** | 3 frame per gerakan, kaku | Halus (vektor), tapi hanya gerakan maskot form login | 2–4 frame per gerakan |
| 2. Terbaca di 24–48 px | Ya, setelah dicerahkan | Ya, piksel besar dan warna terang | Tidak: kotak oranye dengan meja abu, naganya terpotong | Ya, tapi warna polos |
| 3. State | Idle, Idle Battle, Walking, Attack 1–2, Hurt, Death. Tidak ada tidur dan api | **Paling lengkap**: Walk, Run, Fire-breath, Fly, Sit, Sleep, Flap, Dance | Idle, lihat kiri/kanan, tutup mata, kepak sayap. Tidak ada kerja, tidur, api | Idle, Fly, Attack, Die |
| 4. Gaya | **Dark fantasy** | Gaya RPG Maker, agak lucu | Kartun imut, latar oranye menyatu di file | Kartun polos, warna primer |
| Hasil | **Dipilih** | Kalah di kriteria 1 | Kalah di kriteria 2, 3 dan 4 | Kalah di kriteria 1 dan 4 |

Kandidat ikon statis yang lama (Tabler, Game Icons, dll.) tetap ada di `assets/candidates/`.

## Pemetaan state

![State pada 24, 48 dan 96 px](mascot/chosen-states.png)

Urutan di gambar: idle, working, alert, done, sleep.

| State | Kapan | Animasi asli | Frame (30 fps) | Putar |
| --- | --- | --- | --- | --- |
| peek / idle | Tidak ada apa-apa | Idle | 80 | Berulang |
| working | Claude bekerja | Walking | 81 | Berulang |
| alert | Claude menunggu saya | Idle Battle (merunduk, siaga) | 70 | Berulang |
| done | Sesi selesai | Attack 2 (berdiri lalu menerkam) | 102 | Sekali, lalu kembali ke idle |
| sleep | Tidak ada input 5 menit | Death frame 127–301 (rebah) | 88 | Sekali, berhenti di frame terakhir, lalu "bernapas" pelan (skala vertikal 1 → 1,05) |
| wake | Keluar dari sleep | Sheet sleep diputar mundur, 1,6× | 88 | Sekali, lalu animasi state berikutnya |

## Cara pasang

- `scripts/make-dragon-atlas.py` (butuh Pillow) memotong semua frame dengan kotak yang sama (supaya naga berdiri di titik yang sama di semua animasi), mengambil tiap frame kedua (60 → 30 fps), mengecilkan ke tinggi 96 px (2× dari 48 pt), mencerahkan, membalik supaya menghadap kanan, lalu menyusunnya jadi satu grid per animasi dengan 256 warna.
- Hasil di `Resources/Dragon/`: `idle.png`, `working.png`, `alert.png`, `done.png`, `sleep.png` dan `dragon.json` (ukuran frame, kolom, baris, jumlah frame, fps, loop). Total **±1 MB** (batas 5 MB).
- `Views/DragonSpriteView.swift`: satu `CALayer`. Frame berganti lewat `CAKeyframeAnimation` (mode diskret) pada `contentsRect`, jadi yang bekerja render server, bukan SwiftUI. Sheet baru di-decode saat pertama kali diputar.
- Pindah state: crossfade 150 ms (`CATransition`). "Done" sekali lalu idle. Saat notch tertutup atau Reduce Motion aktif, semua animasi dilepas dan yang tampil satu frame diam.
- Rive tidak dipakai lagi, jadi `RiveRuntime` (14 MB) dilepas dari app. App turun dari ±21 MB ke 6,9 MB.
- Kredit: README dan panel About (klik kanan notch → About Wyrmwatch). CC0 tidak mewajibkan atribusi, tapi tetap ditulis.

## Putaran kedua: pilihan lain (17 November 2026)

Naga cokelat dinilai membosankan, jadi dicari lagi. Kandidat gratis yang baru (semua di `~/Downloads/wyrmwatch-dragons/`):

![Pilihan pada 96, 48 dan 24 px](mascot/options.png)

**Dipilih: opsi 5** (Obsidian + api).

- 1–5 memakai naga Cethiel yang sama (satu-satunya dengan gerakan halus), diwarnai ulang, dan di opsi 5 ditambah semburan api dari ["Lots of game effects"](https://opengameart.org/node/52692) (CC0, 32 frame).
- 6: ["Flying Dragon Rework"](https://opengameart.org/node/83655), CC-BY 3.0. Siluet bagus, tapi 3 frame per gerakan.
- 7: ["Wyvern"](https://opengameart.org/node/6760) oleh Clint Bellanger dan Justin Nichol, CC-BY-SA 3.0. Ada terbang dan sembur, 8 frame, tapi di 24 px tidak terbaca.
- Dilihat lalu ditolak karena bukan animasi utuh (hanya potongan tubuh atau 4 frame): 2D Dragon Spritesheet, Dragon 1 (M484), Flappy Dragon.
- Berbayar, tidak diunduh: versi HD Cethiel dengan Roar, Sleeping, Waking Up dan Intimidation (itch.io, $5), Night Dragon ($1), Green Woods Dragon ($2), 2D Dragon Animation Pack ($7).

Yang berubah setelah pilihan itu:

![State baru pada 24, 48 dan 96 px](mascot/chosen-states.png)

Urutan di gambar: idle, working, alert, done (api), flourish, sleep.

- **Warna**: sisik dijadikan hitam di `make-dragon-atlas.py` (warna badan dibuang 85%, digelapkan, sedikit dingin). Bagian terang (perut, tanduk, cakar) dan mata tetap berwarna asli. Di atas notch hitam ia terbaca sebagai abu gelap dengan tepi terang; hitam pekat akan hilang.
- **Done**: sekarang Attack 1 (menarik kepala lalu menjulur), dengan api ditempel di moncong pada frame asli 58–104. Sheet ini 80 px lebih lebar dari yang lain (`frameWidth` per animasi di `dragon.json`), jadi api keluar dari kotak naga ke arah ia menghadap. Di notch live, sisi itu adalah kamera, jadi apinya sebagian tertutup.
- **Flourish**: saat idle, tiap 30–60 detik naga berdiri lalu menerkam sekali (Attack 2, yang dulu dipakai "done"), supaya tidak hanya bernapas.
- Tabel pemetaan state di atas menggambarkan versi pertama (cokelat, done = Attack 2).
- Total sprite ±1,2 MB.

## Putaran ketiga: naga kartun biru (24 Desember 2026)

Permintaan: naga tetap, tapi lebih kartun dan menarik, dengan aksen navy atau biru dan tampilan yang lebih modern. Naga Cethiel adalah render 3D, jadi tidak bisa dibuat kartun hanya dengan mewarnai ulang. Naga yang digambar sendiri ditolak; dicari aset yang sudah jadi.

Kandidat gratis yang dilihat:

| | Lisensi | Gaya | Animasi | Hasil |
| --- | --- | --- | --- | --- |
| [Knight, Princess and Dragon 2](https://akylrum.itch.io/kdp2) oleh akylrum | **CC0** | **Kartun gambar tangan, garis tebal** | Idle 40, Walk 20, Run 20, Jump 20, Attack 14, Attack2 14, Die 20 frame | **Dipilih** |
| [Free Cartoon Dragon Sprite Pack](https://danaida.itch.io/cartoon-dragon-sprite-pack) oleh Danaida | Bebas komersial, tidak boleh didistribusi ulang | Pixel art 64 px | 14 animasi, 1–8 frame | Pixel art, gerakan kasar |
| [Dragon Animation Pack](https://assetpanda.itch.io/blue-dragon-animation-pack) oleh PandaOnLoop | Bebas komersial, tidak boleh didistribusi ulang | Pixel art | Idle 2 frame, tiga serangan | Idle terlalu pendek |
| [Dragon Pixel Art Pack](https://zerox-12.itch.io/dragon-pixel-art-pack) oleh zero | Bebas komersial | Pixel art 16 px | Jalan, terbang, lompat, sembur api | Terlalu kecil dan kasar |
| CraftPix "Dragon 2D Game Character" | Berbayar (min. $0,60) | Kartun vektor | Idle, run, jump, fly, attack, hurt | Berbayar, tidak diunduh |
| LottieFiles (42 animasi "dragon") | Lottie Simple License | Vektor | Kebanyakan logo atau adegan | Butuh runtime Lottie, tidak ada yang lengkap |

Yang dipilih punya lisensi paling bebas (CC0: boleh diubah dan dikirim di app tanpa syarat), satu-satunya yang benar-benar kartun halus dengan banyak frame, dan wajahnya (mata besar, tanduk kecil, moncong bulat) tetap terbaca di 24 px.

![State baru pada 96, 48 dan 24 px](mascot/cartoon-states.png)

Urutan di gambar: idle, working, alert, done, flourish, sleep.

| State | Animasi asli | Frame | fps | Putar |
| --- | --- | --- | --- | --- |
| peek / idle | Idle | 40 | 24 | Berulang; tiap 30–60 detik flourish sekali |
| working | Walk | 20 | 24 | Berulang |
| alert | Jump, lompatan diperkecil supaya muat | 20 | 24 | Berulang |
| done | Attack2 (menerjang dan meninju udara) | 14 | 20 | Sekali, lalu idle |
| flourish | Attack (jab) | 14 | 20 | Sekali, lalu idle |
| sleep | Die (jatuh rebah), lompatannya diperkecil | 20 | 24 | Sekali, lalu bernapas pelan |
| wake | Sheet sleep diputar mundur, kecepatan normal | 20 | 24 | Sekali |

- **Warna** (`make-dragon-atlas.py`): sisik merah jadi biru (hue ±212°, saturasi 82%), pelindung lengan cokelat jadi abu-biru baja, sedangkan mata, tanduk, perut dan cakar tetap. Garis luarnya ikut jadi navy tua.
- **Kotak**: semua animasi dipotong dengan kotak yang sama. Jump dan Die melompat lebih tinggi dari kotak, jadi frame di udara diturunkan sampai kepalanya muat. Lompatannya jadi lebih kecil, tapi kepalanya tidak terpotong. Rasio 1,27 : 1 (dulu 1,8 : 1), jadi di notch live naga lebih ramping. "done" dan "flourish" lebih lebar karena tinjunya keluar dari kotak ke kanan.
- **Yang hilang**: tidak ada api dan tidak ada animasi tidur. Done meninju udara, dan tidur memakai Die. Lihat "Pertanyaan terbuka" di PRD.
- Total sprite ±400 KB (dulu ±1,2 MB). Bangun dari tidur kini diputar dengan kecepatan normal, karena sheet tidurnya pendek (0,8 detik).

## Putaran keempat: naga Cethiel biru tengah malam (24 Desember 2026)

Naga kartun dari putaran ketiga ditolak pada hari yang sama ("jangan terlalu kartun, jelek"). Permintaannya: naga yang bagus dan serius, tetap tema naga, hitam dengan aksen biru, sebagai bagian dari desain baru yang menyeluruh (Midnight, lihat PRD).

Yang dicari lagi:

| | Lisensi | Gaya | Kenapa tidak |
| --- | --- | --- | --- |
| CraftPix "2D Game Dragon Sprite" (naga bersayap, hijau/hitam/merah) | Lisensi CraftPix, berbayar $0,55, tidak boleh redistribusi | Lukisan semi-realistis, ada terbang dan sembur api | Berbayar, dan sprite di repo terhitung redistribusi. Dicatat di "Pertanyaan terbuka" PRD |
| vinish.dev "Ice Dragon" | CC BY 4.0 | Render 3D, sudah biru es | 12 frame idle pada 6 fps (patah-patah), dan ekornya sangat panjang sehingga di 24 pt jadi garis tipis |
| Cethiel "Dragon Sprite - Animated" (HD) | Berbayar $5 | Sama dengan versi gratis, plus Roar, Sleeping, Waking Up | Berbayar; versi gratisnya sudah cukup |
| Elthen "Elder Dragon" (ada varian biru) | Berbayar $5 | Pixel art 192 × 96 | Pixel art |

**Dipilih:** naga Cethiel yang sama dengan putaran pertama dan kedua (CC0, 60 fps, satu-satunya dengan gerakan yang benar-benar halus), diwarnai ulang untuk Midnight:

![State pada 96, 48 dan 24 px](mascot/midnight-states.png)

Urutan di gambar: idle, working, alert, done (api biru), flourish, sleep.

- **Sisik**: kecerahan render dipetakan ke gradasi `#04091A` → `#11234F` → `#264EAA` → `#5A92FC` → `#BED6FF`. Bagian gelap jadi navy tengah malam, tepi yang terkena cahaya jadi biru elektrik. Gradasi ini dipilih dari tiga varian; yang lebih gelap terlalu redup di 24 pt.
- **Perut, tanduk, cakar**: dari warna tulang jadi biru es. **Mata**: dari amber jadi biru menyala (`#78D2FF`).
- **Api**: "Lots of game effects" yang sama, hue-nya diputar ke ±210° (biru aksen); intinya tetap putih.
- Pemetaan state, flourish, dan ukuran sheet sama dengan putaran kedua. Total ±1,1 MB.

## Putaran kelima: cahaya bulan (31 Desember 2026)

Naganya tetap sama, tapi di hitam pekat pada 22 pt ia masih terbaca sebagai gumpalan gelap. Untuk desain Calibre, `make-dragon-atlas.py` menambah satu langkah terakhir (`moonlit`):

![State pada 96, 48 dan 24 px](mascot/moonlit-states.png)

Urutan di gambar: idle, working, alert, done (api biru), flourish, sleep.

- **Lebih terang** (kecerahan ^ 0,60 × 1,10). Hanya kecerahannya yang diangkat; mengangkat tiap kanal warna membuat birunya jadi abu-abu.
- **Tepi atas pucat** (2 px, 50 %) di setiap bagian yang tidak punya apa-apa tepat di atasnya, seperti cahaya bulan di punggungnya. Siluet leher, duri, dan sayap jadi terpisah dari latar.
- Bentuk, animasi, dan pemetaan state tidak berubah. Total ±1,1 MB.
