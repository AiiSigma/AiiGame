const mysql = require('mysql2');

const db = mysql.createConnection({
  host: 'localhost',
  user: 'root',
  password: '',
  database: 'perpustakaan'
});

db.connect((err) => {
  if (err) {
    console.error('Gagal konek ke MySQL:', err.message);
    return;
  }
  console.log('  MySQL Connected!');
});

module.exports = db;
