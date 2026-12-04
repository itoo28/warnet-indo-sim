# WarnetIndo

Simulator manajemen warung internet (warnet) 3D sudut pandang orang pertama (*first-person*) bertema ruko Indonesia, dibangun menggunakan **Godot Engine 4.7** dan **GDScript**.

Pemain berperan sebagai operator sekaligus pemilik warnet yang mengelola operasional harian dari pagi hingga malam: membuka ruko, melayani pelanggan di loket kasir, merakit dan meng-upgrade unit PC secara modular, menjaga kebersihan serta kenyamanan ruangan, hingga mengatur arus kas dan tagihan harian. Seluruh lingkungan ruko, furnitur, komponen PC, karakter NPC, dan material PBR di proyek ini dibangun secara prosedural langsung dari kode tanpa aset 3D eksternal.

## Fitur Utama

### 1. Sistem Kasir & BillingIndo Pro
Meja operator dilengkapi aplikasi desktop **BillingIndo Pro v4.2** yang dapat diakses dengan menekan `E` di depan kasir.
- Memantau status seluruh bilik PC secara langsung (Kosong, Aktif dengan progres waktu, atau Perlu Rakit) dengan filter tampilan.
- Melayani antrean pelanggan di loket secara otomatis (memilih PC terbaik sesuai preferensi) atau memilih bilik secara manual.
- Menambah waktu bermain (+1 Jam) maupun menghentikan sesi secara paksa dari dashboard kasir.
- Mencatat riwayat transaksi harian dan memantau metrik langsung (PC aktif, omzet hari ini, dan kas).

### 2. Rakit & Upgrade PC Modular lewat TokoNet.id
Setiap bilik PC dirakit secara bertahap dari 5 bagian utama: **Meja Bilik** (ditaruh di lantai), serta 4 slot komponen (**Monitor**, **CPU/PC**, **Keyboard & Mouse**, dan **Kursi**).
- Pemesanan dilakukan melalui tab **TokoNet.id** (beli satuan, tambah ke keranjang, atau gunakan tombol isi cepat 4 part Standar / Gaming).
- Barang dikirim dalam bentuk kardus fisik ke **Zona Kurir** di teras depan ruko.
- Penempatan meja dan pendingin menggunakan pratinjau grid 0,5 meter dengan rotasi 90 derajat (`R`) dan fitur pindah posisi (`G`).
- Komponen PC dipasang langsung ke slot meja dengan sorotan visual. Jika slot sudah terisi, part lama otomatis dikemas kembali ke dalam kardus di lantai sehingga dapat dipindahkan ke bilik lain.
- Kombinasi komponen menentukan tarif sewa per jam (minimal Rp 3.500/jam) dan kelas bilik: **STANDAR**, **MID PRO**, atau **VIP GAMING**.

### 3. Pelanggan NPC & Pathfinding Dinamis
- Empat tipe pelanggan dengan profil berbeda: **Bocil Warnet**, **Anak SMA**, **Mahasiswa**, dan **Pro Gamer Lokal**, masing-masing memiliki preferensi PC gaming, peluang meninggalkan sampah, warna pakaian, serta tinggi tubuh yang bervariasi.
- Pelanggan berjalan dari trotoar depan menuju antrean kasir (maksimal 3 slot antrean, batas kesabaran 55 detik) lalu menuju bilik PC menggunakan sistem pathfinding `AStarGrid2D` (`NavGridManager`) yang otomatis diperbarui setiap kali furnitur dipasang atau dipindahkan.

### 4. Kebersihan, Kenyamanan Ruangan & Rating
- Pelanggan dapat meninggalkan sampah (Gelas Es Teh atau Cup Mie Instan) di meja setelah sesi bermain selesai. Setiap sampah menurunkan indeks kenyamanan sebesar 7,5%.
- Memasang pendingin ruangan (Kipas Angin atau AC Standing), membersihkan sampah, serta menyediakan PC spesifikasi tinggi dan koneksi internet cepat akan meningkatkan rating warnet (skala 1.0 hingga 5.0) serta mempercepat kedatangan pelanggan baru.

### 5. Siklus Harian, Pencahayaan & Keuangan
- Waktu operasional berjalan dari pukul **08:00** hingga **23:00** (1 jam dalam game setara 24 detik waktu nyata). Pelanggan baru berhenti masuk pada pukul **21:30**.
- Pencahayaan langit, matahari, kabut, lampu jalanan, serta 4 lampu neon plafon (dikendalikan lewat saklar dinding) berubah mengikuti waktu hari.
- Setelah pukul **18:00** (atau saat warnet tutup dan ruangan kosong), pemain dapat tidur di kasur ruang belakang untuk membayar tagihan tetap harian (Listrik PLN, Internet ISP, dan Sewa Ruko Rp 120.000/hari), melihat **Rekap Harian**, dan memulai hari berikutnya.

## Alur Permainan

Pemain memulai hari pertama dengan modal **Rp 4.000.000**, rating **3.2 / 5.0**, paket internet **IndiSpeed 20 Mbps**, satu bilik PC standar siap pakai (**PC-01**), dan satu meja bilik kosong (**PC-02**).

1. Balik papan **TUTUP / BUKA** di dekat pintu depan (`E`) atau klik tombol status di PC Operator untuk mulai menerima pelanggan.
2. Layani pelanggan yang datang ke kasir (tekan `E` langsung ke pelanggan atau lewat menu **Billing Explorer** di PC Operator).
3. Buka **TokoNet.id** untuk membeli komponen bagi **PC-02** atau menambah meja dan pendingin baru.
4. Ambil kardus kiriman di **Zona Kurir** teras depan, lalu pasang ke lantai atau ke slot meja bilik.
5. Bersihkan sampah di meja, periksa kondisi keuangan serta upgrade paket ISP di tab **ISP & Keuangan**.
6. Saat malam tiba, istirahat di kasur ruang belakang untuk menutup hari dan mengecek laporan laba bersih.

## Katalog Item & Tarif

### Perangkat & Furnitur (`TokoNet.id`)

| Kategori | Nama Item | Harga | Bonus Tarif / Jam | Bonus Nyaman | Listrik / Hari |
| :--- | :--- | ---: | ---: | ---: | ---: |
| Meja Bilik | Meja Bilik Triplek Klasik | Rp 650.000 | +Rp 1.000 | +0% | Rp 0 |
| Meja Bilik | Meja Gaming Carbon LED | Rp 1.350.000 | +Rp 1.800 | +4% | Rp 4.000 |
| Monitor | Monitor LED 19" 60Hz | Rp 650.000 | +Rp 1.000 | +0% | Rp 6.000 |
| Monitor | Monitor Gaming 27" 165Hz | Rp 1.850.000 | +Rp 2.200 | +2% | Rp 11.000 |
| CPU / PC | PC Rakitan Standar (i3 / GTX 1050) | Rp 1.400.000 | +Rp 1.500 | +0% | Rp 16.000 |
| CPU / PC | PC Gaming Sultan (i7 / RTX 4070 RGB) | Rp 3.200.000 | +Rp 3.500 | +2% | Rp 28.000 |
| Keyboard & Mouse | Paket Keyboard + Mouse Warnet | Rp 220.000 | +Rp 500 | +0% | Rp 1.000 |
| Keyboard & Mouse | Set Mechanical RGB + Headset Gaming | Rp 680.000 | +Rp 1.200 | +2% | Rp 2.000 |
| Kursi | Kursi Warnet Plastik / Kantor | Rp 180.000 | +Rp 500 | +0% | Rp 0 |
| Kursi | Kursi Gaming Kulit Recliner | Rp 950.000 | +Rp 1.000 | +4% | Rp 0 |
| Pendingin | Kipas Angin Berdiri 16" | Rp 350.000 | Rp 0 | +18% | Rp 8.000 |
| Pendingin | AC Standing 1.5 PK Inverter | Rp 2.400.000 | Rp 0 | +45% | Rp 55.000 |

### Paket Internet (ISP)

| Tier | Nama Paket | Biaya Pasang | Tagihan / Hari | Pengali Kedatangan | Bonus Kepuasan |
| :---: | :--- | ---: | ---: | :---: | :---: |
| 0 | IndiSpeed 20 Mbps | Bawaan | Rp 35.000 | 1.00x | +0.00 |
| 1 | IndiSpeed 50 Mbps Fiber | Rp 1.200.000 | Rp 55.000 | 1.35x | +0.15 |
| 2 | BizNet Pro 150 Mbps Anti-Lag | Rp 2.800.000 | Rp 90.000 | 1.80x | +0.35 |

### Paket Billing Pelanggan

| Paket | Durasi Paket | Durasi Waktu Nyata | Diskon |
| :--- | :---: | :---: | :---: |
| Personal 1 Jam | 1 Jam | 36 detik | 0% |
| Paket 3 Jam | 3 Jam | 66 detik | 12% |
| Paket Begadang 5 Jam | 5 Jam | 96 detik | 20% |

## Kontrol Permainan

| Tombol | Fungsi |
| :--- | :--- |
| `W` `A` `S` `D` / Panah | Berjalan |
| `Shift` | Lari (*sprint*) |
| `Space` | Lompat |
| `Mouse` | Mengarahkan kamera |
| `E` | Interaksi (buka/tutup warnet, PC Operator, layani pelanggan, angkat kardus, bersihkan sampah, saklar lampu, tidur) |
| `Klik Kiri` atau `E` | Konfirmasi penempatan furnitur atau pemasangan komponen ke bilik PC |
| `G` | Memindahkan posisi meja bilik kosong atau unit pendingin |
| `R` | Memutar furnitur 90 derajat saat mode penempatan |
| `Q` | Membatalkan pemindahan atau menaruh kembali kardus ke lantai |
| `ESC` | Menutup tampilan PC Operator atau melepas/mengunci kursor mouse |

## Teknologi & Persyaratan

- **Engine**: Godot Engine 4.7 (konfigurasi proyek `config_version=5`, fitur `4.7`, `Mobile`)
- **Renderer**: Mobile Renderer (Direct3D 12 untuk Windows)
- **Physics 3D**: Jolt Physics
- **Bahasa**: GDScript

## Cara Menjalankan Proyek

1. Unduh dan pasang [Godot Engine 4.7](https://godotengine.org/download/) (versi standar sudah cukup, tidak memerlukan .NET/Mono).
2. Clone repositori ini ke komputer lokal:
   ```bash
   git clone https://github.com/itoo28/warnet-indo-sim.git
   cd warnet-indo-sim
   ```
3. Buka Godot Project Manager, pilih **Import**, lalu arahkan ke file `project.godot` di dalam folder proyek.
4. Setelah proyek terbuka di editor, tekan `F5` (atau klik tombol **Play**) untuk menjalankan scene utama `scenes/main/main_world.tscn`.

## Struktur Proyek

```text
warnet-indo-sim/
├── project.godot                   # Konfigurasi proyek Godot, autoload, renderer & Jolt Physics
├── icon.svg                        # Ikon aplikasi proyek
├── scenes/
│   ├── main/
│   │   └── main_world.tscn         # Scene utama dunia warnet, ruko, properti awal & UI
│   ├── npc/
│   │   └── customer_npc.tscn       # Scene karakter pelanggan NPC
│   ├── player/
│   │   └── player.tscn             # Scene karakter pemain first-person
│   ├── props/                      # Scene properti interaktif (PC station, kasir, pendingin, kardus, dll.)
│   └── ui/                         # Scene HUD, BillingIndo Pro (OperatorOS), dan Rekap Harian
└── scripts/
    ├── autoload/
    │   ├── event_bus.gd            # Sinyal global antar sistem & pendaftaran input keymap
    │   ├── game_state.gd           # State utama: kas, rating, daftar bilik, antrean, transaksi & tutup hari
    │   ├── item_catalog.gd         # Data katalog item, tier ISP, paket billing, profil NPC & format Rupiah
    │   └── time_manager.gd         # Pengatur jam operasional harian (08:00 - 23:00)
    ├── player/
    │   ├── player_controller.gd    # Pergerakan FPS, head-bob, raycast interaksi & input handler
    │   └── placement_controller.gd # Mode bawa kardus, grid penempatan lantai, rotasi & pasang part slot
    ├── systems/
    │   ├── pc_station.gd           # Logika bilik PC modular, kalkulasi spek/tarif, billing & model 3D
    │   ├── customer_manager.gd     # Spawner pelanggan berdasarkan rating, ISP & kapasitas antrean
    │   ├── customer_npc.gd         # AI state machine pelanggan (antre, main, komplain/rating, pulang)
    │   ├── nav_grid_manager.gd     # Pathfinding AStarGrid2D yang sinkron dengan posisi furnitur
    │   ├── cooling_unit.gd         # Unit kipas angin berputar & AC standing penambah kenyamanan
    │   ├── delivery_box.gd         # Kardus paket kurir TokoNet.id yang dapat diangkat pemain
    │   ├── operator_desk.gd        # Meja loket kasir untuk membuka OperatorOS
    │   ├── open_sign.gd            # Papan BUKA/TUTUP di pintu masuk
    │   ├── light_switch.gd         # Saklar lampu neon plafon ruko
    │   ├── sleep_bed.gd            # Kasur ruang belakang untuk mengakhiri hari
    │   ├── trash_item.gd           # Item sampah meja (gelas es teh / cup mie instan)
    │   └── world_lighting.gd       # Siklus matahari, langit prosedural, kabut & ReflectionProbe
    ├── ui/
    │   ├── hud.gd                  # HUD atas, panduan cepat, crosshair, prompt interaksi & toast
    │   ├── operator_os.gd          # Antarmuka BillingIndo Pro, TokoNet.id & ISP/Keuangan
    │   └── day_summary.gd          # Layar rekap keuangan dan performa harian
    └── world/
        ├── main_world.gd           # Pengelola spawn kardus kiriman di Zona Kurir
        ├── procedural_materials.gd # Generator tekstur PBR prosedural (keramik, kayu, karbon, layar, dll.)
        └── ruko_environment.gd     # Pembangun geometri 3D ruko, poster, jalanan & bangunan tetangga
```
