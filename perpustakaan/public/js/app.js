// ============================================
// APP.JS - Shared utilities for all pages
// ============================================

// Redirect jika belum login
async function checkAuth() {
  try {
    const res = await fetch('/api/check-auth');
    const data = await res.json();
    if (!data.loggedIn) {
      window.location.href = '/login.html';
      return null;
    }
    return data.user;
  } catch (e) {
    window.location.href = '/login.html';
    return null;
  }
}

// Load user info di topbar
async function loadUserInfo(type) {
  const user = await checkAuth();
  if (!user) return;

  document.getElementById('userName').textContent = user.nama;
  document.getElementById('userAvatar').textContent = user.nama.charAt(0).toUpperCase();

  if (type === 'user') {
    const roleEl = document.querySelector('.user-role-label');
    if (roleEl) roleEl.textContent = 'Anggota';
  }
}

// Load statistik dashboard
async function loadStats(role) {
  try {
    const res = await fetch('/api/stats');
    if (res.status === 401) { window.location.href = '/login.html'; return; }
    const data = await res.json();

    if (role === 'admin') {
      document.getElementById('totalBuku').textContent = data.totalBuku;
      document.getElementById('totalAnggota').textContent = data.totalAnggota;
      document.getElementById('totalDipinjam').textContent = data.totalDipinjam;
      document.getElementById('totalKategori').textContent = data.totalKategori;
    } else {
      document.getElementById('sedangDipinjam').textContent = data.sedangDipinjam;
      document.getElementById('selesaiDikembalikan').textContent = data.selesaiDikembalikan;
      document.getElementById('bukuTersedia').textContent = data.bukuTersedia;
    }
  } catch (e) { console.error(e); }
}

// Load peminjaman terbaru (admin dashboard)
async function loadRecentPeminjaman() {
  try {
    const res = await fetch('/api/peminjaman');
    const data = await res.json();
    const tbody = document.getElementById('recentBody');
    const recent = data.slice(0, 5);

    if (!recent.length) {
      tbody.innerHTML = '<tr><td colspan="6" class="td-empty">Belum ada data peminjaman</td></tr>';
      return;
    }

    tbody.innerHTML = recent.map((p, i) => `
      <tr>
        <td>${i + 1}</td>
        <td><strong>${p.nama_anggota || '-'}</strong></td>
        <td><span class="tag tag-neutral">${p.kelas || '-'}</span></td>
        <td>${p.nama_buku || '-'}</td>
        <td>${fmtDate(p.tanggal_pinjam)}</td>
        <td><span class="tag tag-${p.status === 'Dipinjam' ? 'amber' : p.status === 'Dikembalikan' ? 'green' : 'red'}">${p.status}</span></td>
      </tr>
    `).join('');
  } catch (e) {
    document.getElementById('recentBody').innerHTML = '<tr><td colspan="6" class="td-empty">Gagal memuat</td></tr>';
  }
}

// Logout
async function logout() {
  try {
    await fetch('/api/logout', { method: 'POST' });
    window.location.href = '/login.html';
  } catch (e) { window.location.href = '/login.html'; }
}

// Toggle sidebar (mobile)
function toggleSidebar() {
  const sidebar = document.getElementById('sidebar');
  const overlay = document.querySelector('.sidebar-overlay');
  sidebar.classList.toggle('open');
  overlay.classList.toggle('open');
}

// Format tanggal
function fmtDate(tanggal) {
  if (!tanggal) return '-';
  const d = new Date(tanggal);
  return d.toLocaleDateString('id-ID', { day: 'numeric', month: 'short', year: 'numeric' });
}

// Toast notification
function showToast(message) {
  const existing = document.querySelector('.toast');
  if (existing) existing.remove();

  const toast = document.createElement('div');
  toast.className = 'toast';
  toast.innerHTML = `
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#4ADE80" stroke-width="2.5" stroke-linecap="round"><polyline points="20 6 9 17 4 12"/></svg>
    <span>${message}</span>
  `;
  document.body.appendChild(toast);

  setTimeout(() => toast.classList.add('show'), 10);
  setTimeout(() => {
    toast.classList.remove('show');
    setTimeout(() => toast.remove(), 300);
  }, 3000);
}
