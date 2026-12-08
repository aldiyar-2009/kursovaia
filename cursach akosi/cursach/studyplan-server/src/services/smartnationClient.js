/**
 * Клиент колледжского портала SmartNation (Laravel).
 *
 * Вход: GET /ru/{region}/login → cookie + <meta name="csrf-token">,
 *       POST /ru/{region}/login (JSON) с X-CSRF-TOKEN / X-XSRF-TOKEN.
 * Сессия живёт в cookie, поэтому храним свой маленький cookie-jar.
 * Списки отдаются JSON-ом, если добавить ?withFilters=true и X-Requested-With.
 */
const HttpError = require('../utils/httpError');

const BASE_URL = process.env.SN_BASE_URL || 'https://college.smartnation.kz';
const DEFAULT_REGION = process.env.SN_REGION || 'tko';
const USER_AGENT =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36';

class SmartNationClient {
  constructor({ region = DEFAULT_REGION, baseUrl = BASE_URL, fetchImpl = fetch } = {}) {
    this.region = region;
    this.baseUrl = baseUrl;
    this.fetch = fetchImpl;
    this.cookies = new Map();
    this.credentials = null;
  }

  url(path) {
    return `${this.baseUrl}/ru/${this.region}/${path.replace(/^\//, '')}`;
  }

  storeCookies(res) {
    const list = typeof res.headers.getSetCookie === 'function' ? res.headers.getSetCookie() : [];
    for (const c of list) {
      const [pair] = c.split(';');
      const i = pair.indexOf('=');
      if (i > 0) this.cookies.set(pair.slice(0, i).trim(), pair.slice(i + 1).trim());
    }
  }

  cookieHeader() {
    return [...this.cookies].map(([k, v]) => `${k}=${v}`).join('; ');
  }

  xsrf() {
    const v = this.cookies.get('XSRF-TOKEN');
    return v ? decodeURIComponent(v) : undefined;
  }

  async request(path, { method = 'GET', body, json = true, headers = {} } = {}) {
    const res = await this.fetch(path.startsWith('http') ? path : this.url(path), {
      method,
      redirect: 'manual',
      headers: {
        'User-Agent': USER_AGENT,
        Accept: json ? 'application/json, text/plain, */*' : 'text/html,application/xhtml+xml',
        'X-Requested-With': 'XMLHttpRequest',
        ...(this.cookies.size ? { Cookie: this.cookieHeader() } : {}),
        ...(this.xsrf() ? { 'X-XSRF-TOKEN': this.xsrf() } : {}),
        ...(body ? { 'Content-Type': 'application/json' } : {}),
        ...headers,
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    this.storeCookies(res);
    return res;
  }

  /** Вход по ИИН (12 цифр) или логину. Бросает 401 при неверных данных. */
  async login(login, password) {
    const page = await this.request('login', { json: false });
    const html = await page.text();
    const csrf = html.match(/<meta\s+name="csrf-token"\s+content="([^"]+)"/i)?.[1];
    if (!csrf) throw new HttpError(502, 'SmartNation недоступен (нет CSRF-токена)');

    const id = String(login).trim();
    const body = /^\d{12}$/.test(id)
      ? { type: 'iin', iin: id, password }
      : { type: 'login', login: id, password };

    const res = await this.request('login', {
      method: 'POST',
      body,
      headers: { 'X-CSRF-TOKEN': csrf },
    });
    if (res.status === 422 || res.status === 401)
      throw new HttpError(401, 'Неверный логин или пароль SmartNation');
    if (res.status >= 400) throw new HttpError(502, `SmartNation ответил ошибкой ${res.status}`);

    // Laravel отвечает 200/204 без тела либо редиректом — проверяем, что сессия действительно есть.
    const check = await this.request('control/journals?withFilters=true');
    if (check.status !== 200) throw new HttpError(401, 'Неверный логин или пароль SmartNation');
    this.credentials = { login: id, password };
    return true;
  }

  /** GET JSON; при истёкшей сессии (401/419/редирект на логин) один раз перелогинивается. */
  async getJson(path, retry = true) {
    const res = await this.request(path);
    if ([401, 419, 302].includes(res.status) && retry && this.credentials) {
      await this.login(this.credentials.login, this.credentials.password);
      return this.getJson(path, false);
    }
    if (res.status !== 200) throw new HttpError(502, `SmartNation: ${path} → ${res.status}`);
    const text = await res.text();
    try {
      return JSON.parse(text);
    } catch {
      throw new HttpError(502, `SmartNation: ${path} вернул не JSON`);
    }
  }

  async getHtml(path) {
    const res = await this.request(path, { json: false });
    if (res.status !== 200) throw new HttpError(502, `SmartNation: ${path} → ${res.status}`);
    return res.text();
  }

  /** Все страницы списка (Laravel paginate: meta.last_page). */
  async getAllPages(path) {
    const sep = path.includes('?') ? '&' : '?';
    const first = await this.getJson(`${path}${sep}withFilters=true`);
    const items = [...(first.data || [])];
    const last = first.meta?.last_page || 1;
    for (let p = 2; p <= Math.min(last, 20); p++) {
      const page = await this.getJson(`${path}${sep}withFilters=true&page=${p}`);
      items.push(...(page.data || []));
    }
    return items;
  }

  getJournals() {
    return this.getAllPages('control/journals');
  }

  getSummary() {
    return this.getJson('control/summary?withFilters=true');
  }

  getContingent(journalId) {
    return this.getJson(`control/journals/${journalId}/contingent`);
  }

  getRefs(journalId) {
    return this.getJson(`control/journals/${journalId}/refs`);
  }

  getLoadTable(journalId, yearMonth) {
    return this.getJson(
      `control/journals/${journalId}/load-table?year_month=${encodeURIComponent(yearMonth)}`
    );
  }

  /** id дисциплин с назначенными заданиями (есть только в HTML-странице сводки). */
  async getHomeworkDisciplineIds() {
    const html = await this.getHtml('control/assigned-homework/disciplines-list');
    return [...new Set([...html.matchAll(/discipline=(\d+)/g)].map((m) => m[1]))];
  }

  /** Задания по дисциплине: closed=false — открытые, closed=true — закрытые. */
  getHomeworks(disciplineId, { closed = false } = {}) {
    return this.getAllPages(
      `control/assigned-homeworks?discipline=${disciplineId}${closed ? '&closed=1' : ''}`
    );
  }
}

module.exports = { SmartNationClient, DEFAULT_REGION };
