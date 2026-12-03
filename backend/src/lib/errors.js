export class AppError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}
export const badRequest = (m, c = 'bad_request') => new AppError(400, c, m);
export const unauthorized = (m = 'Unauthorized') => new AppError(401, 'unauthorized', m);
export const forbidden = (m = 'Forbidden', c = 'forbidden') => new AppError(403, c, m);
export const notFound = (m = 'Not found') => new AppError(404, 'not_found', m);
export const conflict = (m, c = 'conflict') => new AppError(409, c, m);
