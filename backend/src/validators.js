function validateRegister(req, res, next) {
  const { name, phone, posko_name, password, password_hash } = req.body || {};
  const fail = (message) => res.status(400).json({ ok: false, message });

  if (String(name || '').trim().length < 3) {
    return fail('Nama minimal 3 karakter.');
  }
  if (!/^(\+62|62|0)[0-9]{8,13}$/.test(String(phone || '').trim())) {
    return fail('Nomor telepon tidak valid.');
  }
  if (String(posko_name || '').trim().length < 3) {
    return fail('Nama posko minimal 3 karakter.');
  }
  if (!password_hash && String(password || '').length < 8) {
    return fail('Password minimal 8 karakter.');
  }
  return next();
}

function validateSync(req, res, next) {
  const rules = [
    ['kebutuhan', 'title', 'quantity'],
    ['penerimaan', 'jenis_barang', 'jumlah_diterima'],
    ['penyaluran', 'jenis_barang', 'jumlah'],
  ];

  for (const [list, nameField, qtyField] of rules) {
    const items = req.body?.[list] ?? [];
    if (!Array.isArray(items)) {
      return res
        .status(400)
        .json({ ok: false, message: `Data ${list} harus berupa daftar.` });
    }
    for (const item of items) {
      const valid =
        item?.client_id &&
        String(item[nameField] || '').trim() &&
        Number(item[qtyField]) > 0;
      if (!valid) {
        return res.status(400).json({
          ok: false,
          message: `Data ${list} tidak valid: nama barang wajib diisi dan jumlah harus lebih dari 0.`,
        });
      }
    }
  }
  return next();
}

module.exports = { validateRegister, validateSync };
