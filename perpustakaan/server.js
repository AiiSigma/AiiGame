const express = require('express');
const session = require('express-session');
const bcrypt = require('bcryptjs');
const db = require('./db');
const app = express();

// ============================================
// MIDDLEWARE
// ============================================
app.use(express.json());
app.use(express.static('public'));
app.use(session({
  secret: 'perpustakaan-secret-key-2026',
  resave: false,
  saveUninitialized: false,
  cookie: { maxAge: 86400000 } // 24 jam
}));

// Cek apakah sudah login
function requireLogin(req, res, next) {
  if (!req.session.user) {
    return res.status(401).json({ error: 'Silakan login terlebih dahulu!' });
  }
  next();
}

// Cek apakah role-nya admin
function requireAdmin(req, res, next) {
  if (!req.session.user || req.session.user.role !== 'admin') {
    return res.status(403).json({ error: 'Akses ditolak! Hanya admin yang bisa mengakses.' });
  }
  next();
}

// ============================================
// AUTH: REGISTER (Buat Akun User Baru)
// ============================================
// Logic: User mendaftar -> buat data anggota + buat akun user
app.post('/api/register', (req, res) => {
  const { nama, kelas, no_hp, alamat, username, password } = req.body;

  // Validasi input
  if (!nama || !kelas || !no_hp || !username || !password) {
    return res.status(400).json({ error: 'Semua field wajib diisi!' });
  }

  if (username.length < 3) {
    return res.status(400).json({ error: 'Username minimal 3 karakter!' });
  }

  if (password.length < 5) {
    return res.status(400).json({ error: 'Password minimal 5 karakter!' });
  }

  // Cek apakah username sudah dipakai
  db.query("SELECT username FROM users WHERE username = ?", [username], async (err, result) => {
    if (err) return res.status(500).json({ error: err.message });

    if (result.length > 0) {
      return res.status(400).json({ error: 'Username sudah dipakai! Pilih username lain.' });
    }

    // Hash password
    const hashedPassword = await bcrypt.hash(password, 10);

    // Step 1: Buat data anggota dulu
    db.query(
      "INSERT INTO anggota (nama, kelas, no_hp, alamat) VALUES (?, ?, ?, ?)",
      [nama, kelas, no_hp, alamat || null],
      (err, anggotaResult) => {
        if (err) {
          // Cek duplikat no_hp atau error lain
          return res.status(500).json({ error: 'Gagal membuat data anggota: ' + err.message });
        }

        const id_anggota = anggotaResult.insertId;

        // Step 2: Buat akun user yang terhubung ke anggota
        db.query(
          "INSERT INTO users (username, password, nama, role, id_anggota) VALUES (?, ?, ?, 'user', ?)",
          [username, hashedPassword, nama, id_anggota],
          (err, userResult) => {
            if (err) {
              // Rollback: hapus anggota yang sudah dibuat
              db.query("DELETE FROM anggota WHERE id_anggota = ?", [id_anggota]);
              return res.status(500).json({ error: 'Gagal membuat akun: ' + err.message });
            }

            res.status(201).json({
              message: 'Pendaftaran berhasil! Silakan login.',
              user: {
                id_user: userResult.insertId,
                id_anggota: id_anggota,
                username: username,
                nama: nama,
                role: 'user'
              }
            });
          }
        );
      }
    );
  });
});

// ============================================
// AUTH: LOGIN
// ============================================
app.post('/api/login', (req, res) => {
  const { username, password } = req.body;
  if (!username || !password) {
    return res.status(400).json({ error: 'Username dan password harus diisi!' });
  }

  db.query("SELECT * FROM users WHERE username = ?", [username], async (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    if (result.length === 0) return res.status(401).json({ error: 'Username atau password salah!' });

    const user = result[0];
    const valid = await bcrypt.compare(password, user.password);
    if (!valid) return res.status(401).json({ error: 'Username atau password salah!' });

    req.session.user = {
      id: user.id_user,
      username: user.username,
      nama: user.nama,
      role: user.role,
      id_anggota: user.id_anggota
    };

    res.json({
      message: 'Login berhasil!',
      user: { username: user.username, nama: user.nama, role: user.role }
    });
  });
});

// AUTH: LOGOUT
app.post('/api/logout', (req, res) => {
  req.session.destroy(() => {
    res.json({ message: 'Logout berhasil!' });
  });
});

// AUTH: CEK SESSION
app.get('/api/check-auth', (req, res) => {
  if (!req.session.user) {
    return res.json({ loggedIn: false });
  }
  res.json({
    loggedIn: true,
    user: req.session.user
  });
});

// ============================================
// KATEGORI (Admin Only)
// ============================================
app.get('/api/kategori', requireLogin, (req, res) => {
  db.query("SELECT * FROM kategori ORDER BY id_kategori ASC", (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json(result);
  });
});

app.post('/api/kategori', requireAdmin, (req, res) => {
  const { nama_kategori } = req.body;
  if (!nama_kategori) return res.status(400).json({ error: 'Nama kategori harus diisi!' });
  db.query("INSERT INTO kategori (nama_kategori) VALUES (?)", [nama_kategori], (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json({ message: 'Kategori berhasil ditambahkan!', id: result.insertId });
  });
});

app.delete('/api/kategori/:id', requireAdmin, (req, res) => {
  db.query("DELETE FROM kategori WHERE id_kategori = ?", [req.params.id], (err) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json({ message: 'Kategori berhasil dihapus!' });
  });
});

// ============================================
// BUKU
// ============================================
app.get('/api/buku', requireLogin, (req, res) => {
  db.query(
    `SELECT b.*, k.nama_kategori
     FROM buku b LEFT JOIN kategori k ON b.id_kategori = k.id_kategori
     ORDER BY b.id_buku DESC`,
    (err, result) => {
      if (err) return res.status(500).json({ error: err.message });
      res.json(result);
    }
  );
});

app.post('/api/buku', requireAdmin, (req, res) => {
  const { judul, penulis, id_kategori, isbn, penerbit, tahun_terbit, stok } = req.body;
  if (!judul || !penulis || !id_kategori) {
    return res.status(400).json({ error: 'Judul, penulis, dan kategori wajib diisi!' });
  }
  db.query(
    "INSERT INTO buku (judul, penulis, id_kategori, isbn, penerbit, tahun_terbit, stok) VALUES (?, ?, ?, ?, ?, ?, ?)",
    [judul, penulis, id_kategori, isbn || null, penerbit || null, tahun_terbit || null, stok || 0],
    (err, result) => {
      if (err) return res.status(500).json({ error: err.message });
      res.json({ message: 'Buku berhasil ditambahkan!', id: result.insertId });
    }
  );
});

app.put('/api/buku/:id', requireAdmin, (req, res) => {
  const { judul, penulis, id_kategori, isbn, penerbit, tahun_terbit, stok } = req.body;
  db.query(
    "UPDATE buku SET judul=?, penulis=?, id_kategori=?, isbn=?, penerbit=?, tahun_terbit=?, stok=? WHERE id_buku=?",
    [judul, penulis, id_kategori, isbn, penerbit, tahun_terbit, stok, req.params.id],
    (err) => {
      if (err) return res.status(500).json({ error: err.message });
      res.json({ message: 'Buku berhasil diupdate!' });
    }
  );
});

app.delete('/api/buku/:id', requireAdmin, (req, res) => {
  db.query("DELETE FROM buku WHERE id_buku = ?", [req.params.id], (err) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json({ message: 'Buku berhasil dihapus!' });
  });
});

// ============================================
// ANGGOTA (Admin Only untuk CRUD)
// ============================================
app.get('/api/anggota', requireLogin, (req, res) => {
  db.query("SELECT * FROM anggota ORDER BY id_anggota DESC", (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json(result);
  });
});

app.post('/api/anggota', requireAdmin, (req, res) => {
  const { nama, kelas, no_hp, alamat } = req.body;
  if (!nama || !kelas || !no_hp) {
    return res.status(400).json({ error: 'Nama, kelas, dan no HP wajib diisi!' });
  }
  db.query(
    "INSERT INTO anggota (nama, kelas, no_hp, alamat) VALUES (?, ?, ?, ?)",
    [nama, kelas, no_hp, alamat || null],
    (err, result) => {
      if (err) return res.status(500).json({ error: err.message });
      res.json({ message: 'Anggota berhasil ditambahkan!', id: result.insertId });
    }
  );
});

app.put('/api/anggota/:id', requireAdmin, (req, res) => {
  const { nama, kelas, no_hp, alamat } = req.body;
  db.query(
    "UPDATE anggota SET nama=?, kelas=?, no_hp=?, alamat=? WHERE id_anggota=?",
    [nama, kelas, no_hp, alamat, req.params.id],
    (err) => {
      if (err) return res.status(500).json({ error: err.message });
      res.json({ message: 'Anggota berhasil diupdate!' });
    }
  );
});

app.delete('/api/anggota/:id', requireAdmin, (req, res) => {
  db.query("DELETE FROM anggota WHERE id_anggota = ?", [req.params.id], (err) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json({ message: 'Anggota berhasil dihapus!' });
  });
});

// ============================================
// PEMINJAMAN
// ============================================
app.get('/api/peminjaman', requireLogin, (req, res) => {
  // User hanya bisa lihat peminjaman miliknya sendiri
  const user = req.session.user;
  let query, params;

  if (user.role === 'user') {
    query = `SELECT p.*, a.nama AS nama_anggota, a.kelas, b.judul AS nama_buku
             FROM peminjaman p
             LEFT JOIN anggota a ON p.id_anggota = a.id_anggota
             LEFT JOIN buku b ON p.id_buku = b.id_buku
             WHERE p.id_anggota = ?
             ORDER BY p.id_peminjaman DESC`;
    params = [user.id_anggota];
  } else {
    query = `SELECT p.*, a.nama AS nama_anggota, a.kelas, b.judul AS nama_buku
             FROM peminjaman p
             LEFT JOIN anggota a ON p.id_anggota = a.id_anggota
             LEFT JOIN buku b ON p.id_buku = b.id_buku
             ORDER BY p.id_peminjaman DESC`;
    params = [];
  }

  db.query(query, params, (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    res.json(result);
  });
});

app.post('/api/peminjaman', requireLogin, (req, res) => {
  const user = req.session.user;
  let { id_anggota, id_buku, tanggal_pinjam, tanggal_kembali } = req.body;

  // User: pakai id_anggota miliknya sendiri
  if (user.role === 'user') {
    id_anggota = user.id_anggota;
  }

  // Cek stok
  db.query("SELECT stok, judul FROM buku WHERE id_buku = ?", [id_buku], (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    if (result.length === 0) return res.status(404).json({ error: 'Buku tidak ditemukan!' });
    if (result[0].stok <= 0) return res.status(400).json({ error: `Stok buku "${result[0].judul}" habis!` });

    db.query("UPDATE buku SET stok = stok - 1 WHERE id_buku = ?", [id_buku], () => {
      db.query(
        "INSERT INTO peminjaman (id_anggota, id_buku, tanggal_pinjam, tanggal_kembali, status) VALUES (?, ?, ?, ?, 'Dipinjam')",
        [id_anggota, id_buku, tanggal_pinjam, tanggal_kembali],
        (err, result) => {
          if (err) return res.status(500).json({ error: err.message });
          res.json({ message: 'Peminjaman berhasil!', id: result.insertId });
        }
      );
    });
  });
});

app.put('/api/peminjaman/:id', requireLogin, (req, res) => {
  const id = req.params.id;

  db.query("SELECT id_buku, status FROM peminjaman WHERE id_peminjaman = ?", [id], (err, result) => {
    if (err) return res.status(500).json({ error: err.message });
    if (result.length === 0) return res.status(404).json({ error: 'Peminjaman tidak ditemukan!' });
    if (result[0].status === 'Dikembalikan') return res.status(400).json({ error: 'Buku sudah dikembalikan!' });

    const id_buku = result[0].id_buku;

    db.query(
      "UPDATE peminjaman SET status='Dikembalikan', tanggal_kembali=CURRENT_DATE WHERE id_peminjaman=?",
      [id],
      () => {
        db.query("UPDATE buku SET stok = stok + 1 WHERE id_buku = ?", [id_buku], (err2) => {
          if (err2) return res.status(500).json({ error: err2.message });
          res.json({ message: 'Buku berhasil dikembalikan!' });
        });
      }
    );
  });
});

// ============================================
// STATISTIK DASHBOARD
// ============================================
app.get('/api/stats', requireLogin, (req, res) => {
  const user = req.session.user;

  if (user.role === 'admin') {
    const q1 = "SELECT COUNT(*) AS total FROM buku";
    const q2 = "SELECT COUNT(*) AS total FROM anggota";
    const q3 = "SELECT COUNT(*) AS total FROM peminjaman WHERE status='Dipinjam'";
    const q4 = "SELECT COUNT(*) AS total FROM kategori";

    db.query(q1, (e1, buku) => {
      db.query(q2, (e2, anggota) => {
        db.query(q3, (e3, pinjam) => {
          db.query(q4, (e4, kategori) => {
            res.json({
              totalBuku: buku[0].total,
              totalAnggota: anggota[0].total,
              totalDipinjam: pinjam[0].total,
              totalKategori: kategori[0].total
            });
          });
        });
      });
    });
  } else {
    // Stats untuk user: buku yang dipinjam, total buku tersedia
    const q1 = "SELECT COUNT(*) AS total FROM peminjaman WHERE id_anggota = ? AND status='Dipinjam'";
    const q2 = "SELECT COUNT(*) AS total FROM peminjaman WHERE id_anggota = ? AND status='Dikembalikan'";
    const q3 = "SELECT COUNT(*) AS total FROM peminjaman WHERE id_anggota = ?";
    const q4 = "SELECT COUNT(*) AS total FROM buku WHERE stok > 0";

    db.query(q1, [user.id_anggota], (e1, dipinjam) => {
      db.query(q2, [user.id_anggota], (e2, selesai) => {
        db.query(q3, [user.id_anggota], (e3, total) => {
          db.query(q4, (e4, tersedia) => {
            res.json({
              sedangDipinjam: dipinjam[0].total,
              selesaiDikembalikan: selesai[0].total,
              totalPeminjaman: total[0].total,
              bukuTersedia: tersedia[0].total
            });
          });
        });
      });
    });
  }
});

// ============================================
// SERVER
// ============================================
const PORT = 3000;
app.listen(PORT, () => {
  console.log('========================================');
  console.log('  PERPUSTAKAAN APP v3.0 - FINAL');
  console.log('========================================');
  console.log(`  Server : http://localhost:${PORT}`);
  console.log(`  Admin  : admin / admin123`);
  console.log(`  User   : Daftar dulu di /daftar.html`);
  console.log('========================================');
});
