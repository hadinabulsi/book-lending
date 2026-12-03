import { conflict, notFound } from '../lib/errors.js';

export function booksService({ books, favorites }) {
  return {
    /** Readers never see archived books; the owner sees them too (flagged `archived`). */
    list: (user, q) => books.list({ ...q, includeArchived: user.role === 'owner' }),
    get(id, user) {
      const b = books.byId(id);
      if (!b || (b.archived && user?.role !== 'owner')) throw notFound('Book not found');
      return b;
    },
    create(data) {
      if (data.externalId && books.byExternalId(data.externalId))
        throw conflict('Book already imported', 'already_imported');
      return books.create(data);
    },
    update(id, data) {
      const b = books.update(id, data);
      if (!b) throw notFound('Book not found');
      return b;
    },
    /** Deletes a book nobody ever ordered; a book with order history is archived instead. */
    remove(id) {
      this.get(id, { role: 'owner' });
      if (books.hasOrders(id)) {
        books.update(id, { archived: true });
        return { archived: true };
      }
      books.remove(id);
      return { archived: false };
    },
    favorites: (userId) => favorites.list(userId).filter((b) => !b.archived),
    addFavorite(userId, bookId) {
      this.get(bookId, { role: 'borrower' });
      favorites.add(userId, bookId);
    },
    removeFavorite: (userId, bookId) => favorites.remove(userId, bookId),
  };
}
