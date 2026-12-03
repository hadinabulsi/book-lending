export function notificationsRepo(db) {
  return {
    add: (userId, ar, en) =>
      db.prepare('INSERT INTO notifications (user_id, text_ar, text_en) VALUES (?,?,?)').run(userId, ar, en),
    list: (userId) =>
      db
        .prepare(
          'SELECT id, text_ar AS ar, text_en AS en, created_at AS createdAt FROM notifications WHERE user_id = ? ORDER BY id DESC LIMIT 200',
        )
        .all(userId),
  };
}
