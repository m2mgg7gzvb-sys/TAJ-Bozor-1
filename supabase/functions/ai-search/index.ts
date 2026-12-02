// Умный поиск: подбирает варианты написания и синонимы для запроса через Google Gemini (бесплатный тариф).
// Вызывается из приложения только тогда, когда обычный поиск ничего не нашёл.
// Секреты (Supabase → Edge Functions → Secrets): GEMINI_API_KEY (обязательно),
// GEMINI_MODEL (необязательно, по умолчанию gemini-2.5-flash).
// Без ключа функция отвечает пустым списком, и приложение работает как раньше.
const MODEL = Deno.env.get('GEMINI_MODEL') ?? 'gemini-2.5-flash';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('method not allowed', { status: 405 });

  let query = '';
  try {
    const body = await req.json();
    query = String(body?.query ?? '').trim().slice(0, 120);
  } catch {
    return new Response('bad json', { status: 400 });
  }
  if (!query) return Response.json({ terms: [] });

  const key = Deno.env.get('GEMINI_API_KEY');
  if (!key) return Response.json({ terms: [] }, { status: 503 });

  const prompt =
    'Пользователь ищет объявления на торговой площадке в Таджикистане (машины, недвижимость, товары). ' +
    `Запрос: "${query}". ` +
    'Верни JSON вида {"terms": [...]}: до 8 коротких слов для поиска по названию и описанию объявлений — ' +
    'варианты написания на русском, таджикском и латинице, бренды и модели в латинице, синонимы. Без пояснений.';

  let res: Response;
  try {
    res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ parts: [{ text: prompt }] }],
        generationConfig: { responseMimeType: 'application/json', temperature: 0.2, maxOutputTokens: 200 },
      }),
    });
  } catch {
    return Response.json({ terms: [] }, { status: 502 });
  }
  if (!res.ok) return Response.json({ terms: [] }, { status: 502 });

  const data = await res.json();
  const text: string = data?.candidates?.[0]?.content?.parts?.[0]?.text ?? '{}';
  let raw: unknown[] = [];
  try {
    const parsed = JSON.parse(text);
    if (Array.isArray(parsed?.terms)) raw = parsed.terms;
  } catch {
    // Ответ не JSON — считаем, что вариантов нет.
  }

  // Ответ модели не доверяем: оставляем только короткие буквенно-цифровые слова.
  const terms = raw
    .filter((t): t is string => typeof t === 'string')
    .map((t) => t.replace(/[^\p{L}\p{N} -]/gu, '').trim())
    .filter((t) => t.length >= 2 && t.length <= 30)
    .slice(0, 8);

  return Response.json({ terms });
});
