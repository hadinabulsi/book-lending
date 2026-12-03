// JSON Schemas used by Fastify for request validation (Ajv under the hood).
const phone = { type: 'string', pattern: '^09\\d{8}$' };
const id = { type: 'integer', minimum: 1 };
export const idParams = { type: 'object', required: ['id'], properties: { id } };

export const registerBody = {
  type: 'object',
  required: ['name', 'phone', 'password', 'role'],
  additionalProperties: false,
  properties: {
    name: { type: 'string', minLength: 1, maxLength: 80, pattern: '\\S' },
    phone,
    password: { type: 'string', minLength: 8, maxLength: 100 },
    role: { type: 'string', enum: ['owner', 'borrower'] },
    inviteCode: { type: 'string', maxLength: 100 },
  },
};
export const loginBody = {
  type: 'object',
  required: ['phone', 'password'],
  additionalProperties: false,
  properties: { phone, password: { type: 'string', minLength: 1 } },
};
const bookFields = {
  title: { type: 'string', minLength: 1, maxLength: 200, pattern: '\\S' },
  author: { type: 'string', minLength: 1, maxLength: 200, pattern: '\\S' },
  category: { type: 'string', minLength: 1, maxLength: 60, pattern: '\\S' },
  quantity: { type: 'integer', minimum: 0, maximum: 10000 },
  price: { type: 'number', minimum: 0, maximum: 100000000 },
  description: { type: 'string', maxLength: 2000 },
  coverUrl: { type: ['string', 'null'], pattern: '^https://covers\\.openlibrary\\.org/', maxLength: 300 },
  externalId: { type: 'string', pattern: '^/works/OL\\d+W$' },
};
export const createBookBody = {
  type: 'object',
  required: ['title', 'author', 'category', 'quantity', 'price'],
  additionalProperties: false,
  properties: bookFields,
};
const updatable = {
  ...Object.fromEntries(Object.entries(bookFields).filter(([k]) => k !== 'externalId')),
  archived: { type: 'boolean' },
};
export const updateBookBody = {
  type: 'object',
  minProperties: 1,
  additionalProperties: false,
  properties: updatable,
};
export const listBooksQuery = {
  type: 'object',
  additionalProperties: false,
  properties: {},
};
export const ordersListQuery = {
  type: 'object',
  additionalProperties: false,
  properties: {
    limit: { type: 'integer', minimum: 1, maximum: 200, default: 100 },
  },
};
export const placeOrderBody = {
  type: 'object',
  required: ['address', 'payment', 'items'],
  additionalProperties: false,
  properties: {
    address: { type: 'string', minLength: 3, maxLength: 300, pattern: '\\S{2}' },
    payment: { type: 'string', enum: ['cash', 'transfer'] },
    items: {
      type: 'array',
      minItems: 1,
      maxItems: 20,
      items: {
        type: 'object',
        required: ['bookId', 'returnDate'],
        additionalProperties: false,
        properties: { bookId: id, returnDate: { type: 'string', format: 'date' } },
      },
    },
  },
};
export const statusBody = {
  type: 'object',
  required: ['status'],
  additionalProperties: false,
  properties: {
    status: { type: 'string', enum: ['preparing', 'sent', 'received', 'returned', 'cancelled', 'rejected'] },
  },
};
export const paidBody = {
  type: 'object',
  required: ['paid'],
  additionalProperties: false,
  properties: { paid: { type: 'boolean' } },
};
export const reportQuery = {
  type: 'object',
  additionalProperties: false,
  properties: { days: { type: 'integer', enum: [7, 30, 90], default: 30 } },
};
export const catalogQuery = {
  type: 'object',
  required: ['q'],
  additionalProperties: false,
  properties: {
    q: { type: 'string', minLength: 2, maxLength: 100 },
    limit: { type: 'integer', minimum: 1, maximum: 20, default: 10 },
  },
};
export const updateUserBody = {
  type: 'object',
  minProperties: 1,
  additionalProperties: false,
  properties: {
    name: { type: 'string', minLength: 1, maxLength: 80, pattern: '\\S' },
    role: { type: 'string', enum: ['owner', 'borrower'] },
    active: { type: 'boolean' },
    password: { type: 'string', minLength: 8, maxLength: 100 },
  },
};
export const noticeBody = {
  type: 'object',
  required: ['text'],
  additionalProperties: false,
  properties: { text: { type: 'string', minLength: 1, maxLength: 300, pattern: '\\S' }, userId: id },
};
