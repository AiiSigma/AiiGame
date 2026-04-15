-- ============================================
-- DATABASE PERPUSTAKAAN - FINAL VERSION v3.0
-- Aplikasi Perpustakaan Berbasis Web
-- 
-- LOGIC BARU:
-- - Admin: username & password di-hardcode di database
-- - User: harus DAFTAR dulu, baru bisa login
--   (saat daftar, otomatis buat data anggota + akun user)
-- ============================================

CREATE DATABASE IF NOT EXISTS perpustakaan;
USE perpustakaan;

-- ============================================
-- TABEL KATEGORI
-- ============================================
CREATE TABLE IF NOT EXISTS kategori (
  id_kategori INT AUTO_INCREMENT PRIMARY KEY,
  nama_kategori VARCHAR(100) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================
-- TABEL ANGGOTA
-- ============================================
CREATE TABLE IF NOT EXISTS anggota (
  id_anggota INT AUTO_INCREMENT PRIMARY KEY,
  nama VARCHAR(100) NOT NULL,
  kelas VARCHAR(20) NOT NULL,
  no_hp VARCHAR(15) NOT NULL,
  alamat TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================
-- TABEL BUKU
-- ============================================
CREATE TABLE IF NOT EXISTS buku (
  id_buku INT AUTO_INCREMENT PRIMARY KEY,
  judul VARCHAR(200) NOT NULL,
  penulis VARCHAR(150) NOT NULL,
  id_kategori INT NOT NULL,
  isbn VARCHAR(20),
  penerbit VARCHAR(100),
  tahun_terbit YEAR,
  stok INT NOT NULL DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (id_kategori) REFERENCES kategori(id_kategori) ON DELETE CASCADE ON UPDATE CASCADE
);

-- ============================================
-- TABEL USERS (Login System)
-- - Admin: sudah di-hardcode di database
-- - User: dibuat otomatis saat pendaftaran
-- 
-- "users" dipakai (bukan "user") karena "user" 
-- adalah reserved keyword di MySQL
-- ============================================
CREATE TABLE IF NOT EXISTS users (
  id_user INT AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(50) NOT NULL UNIQUE,
  password VARCHAR(255) NOT NULL,
  nama VARCHAR(100) NOT NULL,
  role ENUM('admin', 'user') NOT NULL DEFAULT 'user',
  id_anggota INT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (id_anggota) REFERENCES anggota(id_anggota) ON DELETE SET NULL ON UPDATE CASCADE
);

-- ============================================
-- TABEL PEMINJAMAN
-- ============================================
CREATE TABLE IF NOT EXISTS peminjaman (
  id_peminjaman INT AUTO_INCREMENT PRIMARY KEY,
  id_anggota INT NOT NULL,
  id_buku INT NOT NULL,
  tanggal_pinjam DATE NOT NULL,
  tanggal_kembali DATE,
  status ENUM('Dipinjam', 'Dikembalikan', 'Terlambat') NOT NULL DEFAULT 'Dipinjam',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (id_anggota) REFERENCES anggota(id_anggota) ON DELETE CASCADE ON UPDATE CASCADE,
  FOREIGN KEY (id_buku) REFERENCES buku(id_buku) ON DELETE CASCADE ON UPDATE CASCADE
);

-- ============================================
-- DATA CONTOH
-- ============================================

-- Kategori
INSERT INTO kategori (nama_kategori) VALUES
('Fiksi'), ('Sains'), ('Sejarah'), ('Bahasa'), ('Matematika'), ('Teknologi'), ('Agama');

-- Anggota Contoh (data awal, bukan dari pendaftaran)
INSERT INTO anggota (nama, kelas, no_hp, alamat) VALUES
('Ahmad Rizky', 'XII RPL 1', '081234567890', 'Jl. Merdeka No. 10'),
('Siti Nurhaliza', 'XI TKJ 2', '081298765432', 'Jl. Pahlawan No. 25'),
('Budi Pratama', 'X MM 1', '085612345678', 'Jl. Sudirman No. 5'),
('Dewi Lestari', 'X RPL 2', '087812345678', 'Jl. Gatot Subroto No. 15'),
('Eka Putri', 'XI RPL 1', '089612345670', 'Jl. Diponegoro No. 8'),
('Fajar Nugroho', 'XII TKJ 1', '081345678901', 'Jl. Ahmad Yani No. 3');

-- Buku
INSERT INTO buku (judul, penulis, id_kategori, isbn, penerbit, tahun_terbit, stok) VALUES
('Laskar Pelangi', 'Andrea Hirata', 1, '978-979-1227-00-2', 'Bentang Pustaka', 2005, 5),
('Bumi Manusia', 'Pramoedya Ananta Toer', 1, '978-979-9731-28-0', 'Hasta Mitra', 1980, 3),
('Negeri 5 Menara', 'Ahmad Fuadi', 1, '978-979-22-6032-5', 'Gramedia Pustaka Utama', 2009, 4),
('Fisika Dasar Universitas', 'Halliday & Resnick', 2, '978-0-471-32057-5', 'John Wiley & Sons', 2013, 4),
('Biologi Campbell', 'Neil Campbell', 2, '978-0-321-55823-7', 'Pearson', 2008, 2),
('Sejarah Indonesia Modern', 'M.C. Ricklefs', 3, '978-979-9023-44-0', 'Serambi Ilmu Semesta', 2005, 6),
('Atlas Sejarah Dunia', 'Jeremy Black', 3, '978-602-291-001-1', 'Penerbit Erlangga', 2010, 3),
('Tata Bahasa Baku Indonesia', 'Hasan Alwi', 4, '978-979-22-1001-6', 'Balai Pustaka', 2011, 7),
('Matematika Kelas 10', 'Budi Santoso', 5, '978-602-244-001-2', 'Erlangga', 2022, 8),
('Pemrograman Web', 'Raharjo', 6, '978-602-8759-01-1', 'Andi Offset', 2021, 5);

-- ============================================
-- ADMIN ACCOUNT (hardcoded di database)
-- Password: admin123 (bcrypt hash)
-- Role: admin
-- id_anggota: NULL (admin bukan anggota)
-- ============================================
INSERT INTO users (username, password, nama, role, id_anggota) VALUES
('admin', '$2a$10$S2xEEupg2/.K3S2DWKQ8perlw2QwgzDzVS1Q/jKHonyXCWPtsIbQC', 'Administrator', 'admin', NULL);

-- Catatan: User biasa HARUS DAFTAR melalui halaman pendaftaran
-- Saat daftar, sistem otomatis membuat data anggota + akun user

-- Peminjaman Contoh
INSERT INTO peminjaman (id_anggota, id_buku, tanggal_pinjam, tanggal_kembali, status) VALUES
(1, 1, '2026-04-01', '2026-04-08', 'Dipinjam'),
(2, 2, '2026-04-02', '2026-04-09', 'Dikembalikan'),
(3, 4, '2026-04-03', '2026-04-10', 'Dipinjam'),
(4, 7, '2026-03-20', '2026-03-27', 'Dikembalikan'),
(1, 10, '2026-03-15', '2026-03-22', 'Terlambat');
