// Paylaşım kartı (WhatsApp durumu) arka planlarını Cloudflare Workers AI ile üretir.
// Hesabın ücretsiz günlük kotası kullanılır (10.000 nöron/gün; bir görsel ~160 nöron).
// Çıktı: ./out/<ad>-<n>.jpg. Seçilenler sıkıştırılıp assets/share_backgrounds/'a konur.
// Ayrıntı: store_listing/PAYLASIM_KARTI.md
//
//   node tool/share_backgrounds/generate.mjs [ad1,ad2,...]
//
// Gerekenler: site/ klasöründe `npm install` (wrangler buradan alınır) ve `npx wrangler login`.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(path.resolve(here, '../../site/package.json'));
const { getPlatformProxy } = require('wrangler');

const only = process.argv[2] ?? '';
const seeds = [11, 23];

const common = 'no text, no letters, no words, no watermark, no people, no faces';
const scenes = {
  dusk: 'Silhouette of a mosque with domes and slender minarets low on the horizon at dusk, smooth gradient sky from deep indigo to warm peach and rose, a thin crescent moon, soft atmospheric haze, minimalist cinematic wallpaper, vast empty calm sky filling the upper two thirds',
  desert: 'Golden hour desert sand dunes with soft rippled textures, warm amber and rose light, wide calm pale sky, minimalist fine art landscape photography, lots of empty space in the middle',
  night: 'Deep navy blue night sky full of soft glowing stars and a faint milky way, a thin crescent moon, a low dark silhouette of hills at the very bottom, dreamy minimal phone wallpaper, empty dark space in the center',
  flowers: 'Soft watercolor painting of delicate white and blush pink flowers and leaves framing only the bottom and top corners, warm cream paper texture, airy and elegant, large empty clean area in the center',
  parchment: 'Antique warm cream parchment paper texture with a delicate thin gold Islamic geometric ornament border around the edges, soft vignette, top view, completely plain empty center',
  sea: 'Calm sea at dawn, soft pastel sky in lavender and pale gold, gentle reflections on still water, light mist, minimalist serene phone wallpaper, empty sky in the center',
  olive: 'Minimal aesthetic photo of soft shadows of an olive branch falling on a warm beige plaster wall, gentle natural sunlight, calm, plenty of negative space',
  emerald: 'Rich deep emerald green background with a faint subtle gold Islamic arabesque geometric pattern, luxurious soft lighting, dark vignette, plain empty center',
  // İkinci tur: yazı ortaya geldiği için sahne kenarlara itildi
  duskb: 'Tall smooth dusk sky gradient from deep indigo at the top to warm peach and rose near the bottom, a small thin crescent moon very close to the top edge, a small dark silhouette of a mosque with domes and minarets only along the very bottom edge occupying less than one fifth of the height, the whole middle is empty calm sky, minimalist phone wallpaper',
  desertb: 'Soft pale peach and lilac evening sky filling most of the frame, low golden sand dunes only in the bottom quarter of the image with gentle rippled texture, minimalist fine art photography, huge calm empty sky in the middle',
  oliveb: 'Minimal aesthetic photo of a warm beige plaster wall, soft shadow of a small olive branch only in the top right corner, the rest of the wall plain and evenly lit, gentle natural sunlight, lots of negative space',
};

const outDir = path.join(here, 'out');
fs.mkdirSync(outDir, { recursive: true });

const { env, dispose } = await getPlatformProxy({ configPath: path.join(here, 'wrangler.jsonc') });

/** FLUX.2 klein: çok parçalı form; dikey 9:16 boyut denenir. */
async function klein(prompt, seed) {
  const form = new FormData();
  form.append('prompt', prompt);
  form.append('width', '768');
  form.append('height', '1344');
  form.append('seed', String(seed));
  const body = new Response(form);
  const res = await env.AI.run('@cf/black-forest-labs/flux-2-klein-4b', {
    multipart: { body: body.body, contentType: body.headers.get('content-type') },
  });
  return res.image;
}

/** FLUX.1 schnell: JSON; 1024x1024 kare. */
async function schnell(prompt, seed) {
  const res = await env.AI.run('@cf/black-forest-labs/flux-1-schnell', { prompt, steps: 8, seed });
  return res.image;
}

let useKlein = true;
for (const [name, scene] of Object.entries(scenes)) {
  if (only && !only.split(',').includes(name)) continue;
  for (const [i, seed] of seeds.entries()) {
    const prompt = `${scene}. ${common}.`;
    let b64 = null;
    let model = '';
    if (useKlein) {
      try {
        b64 = await klein(prompt, seed);
        model = 'flux-2-klein-4b';
      } catch (e) {
        console.log(`klein kullanilamadi, schnell'e geciliyor: ${String(e.message ?? e).slice(0, 200)}`);
        useKlein = false;
      }
    }
    if (!b64) {
      b64 = await schnell(prompt, seed);
      model = 'flux-1-schnell';
    }
    const file = path.join(outDir, `${name}-${i + 1}.jpg`);
    fs.writeFileSync(file, Buffer.from(b64, 'base64'));
    console.log(`${name}-${i + 1}.jpg  ${model}  ${(fs.statSync(file).size / 1024).toFixed(0)} KB`);
  }
}
await dispose();
