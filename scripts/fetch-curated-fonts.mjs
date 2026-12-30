#!/usr/bin/env node
// SPDX-FileCopyrightText: AloneOffice contributors
// SPDX-License-Identifier: AGPL-3.0-only
//
// Downloads ~90 curated Latin/Latin-Ext Google Fonts families (Regular, Bold,
// Italic, Bold Italic static TTFs) from Google's official fonts.googleapis.com /
// fonts.gstatic.com CDN into <targetDir>/google-fonts/.

import fs from 'node:fs';
import https from 'node:https';
import path from 'node:path';

const targetRoot = process.argv[2] || '/custom-fonts';
const outDir = path.join(targetRoot, 'google-fonts');
fs.mkdirSync(outDir, { recursive: true });

// Curated Google Fonts covering Geometric (Century Gothic/Futura style),
// Grotesques (Goldplay/Helvetica/Modern UI style), Humanist Sans, Editorial Serifs,
// Slab Serifs, Monospace (Courier Prime, JetBrains Mono, Fira Code), Display & Script.
const FAMILIES = [
  // Geometric Sans (Century Gothic / Futura / Goldplay alternatives)
  'Jost', 'Questrial', 'League Spartan', 'Poppins', 'Montserrat',
  'Nunito', 'Nunito Sans', 'Quicksand', 'Comfortaa', 'Josefin Sans',
  'Urbanist', 'Outfit', 'Plus Jakarta Sans', 'Lexend', 'Varela Round', 'Fredoka',
  // Grotesques & Neo-Grotesques (Helvetica / Grotesque alternatives)
  'Inter', 'Space Grotesk', 'Bricolage Grotesque', 'Hanken Grotesk',
  'Schibsted Grotesk', 'Darker Grotesque', 'Work Sans', 'DM Sans', 'Manrope',
  'Archivo', 'Archivo Narrow', 'Rubik', 'Barlow', 'Barlow Condensed',
  'IBM Plex Sans', 'Public Sans', 'Figtree', 'Albert Sans', 'Sora', 'Syne', 'Chivo',
  // Humanist & Classic Sans
  'Roboto', 'Open Sans', 'Lato', 'Raleway', 'Source Sans 3', 'PT Sans',
  'Mulish', 'Cabin', 'Karla', 'Fira Sans', 'Titillium Web', 'Exo 2',
  'Merriweather Sans', 'Signika', 'Maven Pro', 'Assistant', 'Ubuntu',
  // Editorial & Classic Serifs
  'Playfair Display', 'Merriweather', 'Lora', 'PT Serif', 'Source Serif 4',
  'EB Garamond', 'Cormorant Garamond', 'Libre Baskerville', 'Crimson Text',
  'Crimson Pro', 'Bitter', 'Vollkorn', 'Domine', 'Spectral', 'Alegreya',
  'Fraunces', 'Bodoni Moda', 'DM Serif Display', 'Cinzel', 'IBM Plex Serif',
  // Slab Serifs
  'Roboto Slab', 'Zilla Slab', 'Arvo', 'Bree Serif',
  // Monospace (Courier & Coding)
  'Courier Prime', 'JetBrains Mono', 'Fira Code', 'Source Code Pro',
  'IBM Plex Mono', 'Roboto Mono', 'Space Mono', 'Inconsolata', 'Ubuntu Mono',
  // Display & Handwriting / Script
  'Oswald', 'Bebas Neue', 'Anton', 'Abril Fatface', 'Righteous',
  'Dancing Script', 'Pacifico', 'Caveat', 'Satisfy', 'Great Vibes',
  'Permanent Marker', 'Indie Flower', 'Patrick Hand'
];

// Android 2.2 UA instructs Google Fonts CSS2 API to return full unsubsetted static TrueType (.ttf) files.
const TTF_UA = 'Mozilla/5.0 (Linux; U; Android 2.2)';

function fetchBuffer(url, redirects = 3) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { headers: { 'User-Agent': TTF_UA }, timeout: 20000 }, res => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location && redirects > 0) {
        res.resume();
        return resolve(fetchBuffer(res.headers.location, redirects - 1));
      }
      if (res.statusCode !== 200) {
        res.resume();
        return reject(new Error(`HTTP ${res.statusCode} for ${url}`));
      }
      const chunks = [];
      res.on('data', c => chunks.push(c));
      res.on('end', () => resolve(Buffer.concat(chunks)));
    });
    req.on('timeout', () => req.destroy(new Error(`Timeout for ${url}`)));
    req.on('error', reject);
  });
}

async function fetchFamilyCss(family) {
  const enc = encodeURIComponent(family).replace(/%20/g, '+');
  const candidates = [
    `https://fonts.googleapis.com/css2?family=${enc}:ital,wght@0,400;0,700;1,400;1,700`,
    `https://fonts.googleapis.com/css2?family=${enc}:wght@400;700`,
    `https://fonts.googleapis.com/css2?family=${enc}`
  ];
  for (const url of candidates) {
    try {
      const buf = await fetchBuffer(url);
      const css = buf.toString('utf8');
      if (css.includes('@font-face')) return css;
    } catch {
      // Fall back to simpler weight query for single-weight display/script fonts
    }
  }
  return null;
}

async function downloadFamily(family) {
  const css = await fetchFamilyCss(family);
  if (!css) {
    console.warn(`[warn] Skipped ${family} (not returned by CSS2 API)`);
    return 0;
  }
  const blocks = css.match(/@font-face\s*\{[^}]+\}/g) || [];
  const safeName = family.replace(/[^a-zA-Z0-9]+/g, '');
  const seen = new Set();
  let count = 0;
  for (const block of blocks) {
    const style = (block.match(/font-style:\s*(\w+)/) || [])[1] || 'normal';
    const weight = (block.match(/font-weight:\s*(\d+)/) || [])[1] || '400';
    const ttfUrl = (block.match(/url\((https:\/\/[^)]+\.ttf)\)/) || [])[1];
    if (!ttfUrl) continue;
    const key = `${weight}-${style}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const suffix =
      weight === '700' && style === 'italic' ? 'BoldItalic' :
      weight === '700' ? 'Bold' :
      style === 'italic' ? 'Italic' : 'Regular';
    const filePath = path.join(outDir, `${safeName}-${suffix}.ttf`);
    const ttfBuf = await fetchBuffer(ttfUrl);
    fs.writeFileSync(filePath, ttfBuf);
    count++;
  }
  return count;
}

async function main() {
  console.log(`Downloading ${FAMILIES.length} curated Google Fonts families to ${outDir}...`);
  let totalFiles = 0;
  let okFamilies = 0;
  const concurrency = 8;
  for (let i = 0; i < FAMILIES.length; i += concurrency) {
    const batch = FAMILIES.slice(i, i + concurrency);
    const results = await Promise.all(batch.map(f => downloadFamily(f).catch(err => {
      console.warn(`[warn] Failed ${f}: ${err.message}`);
      return 0;
    })));
    for (const c of results) {
      if (c > 0) okFamilies++;
      totalFiles += c;
    }
  }
  console.log(`Downloaded ${totalFiles} TTF files across ${okFamilies}/${FAMILIES.length} Google Fonts families.`);
  if (okFamilies < 50) {
    throw new Error(`Too few font families downloaded (${okFamilies}); check network connectivity.`);
  }
}

main().catch(err => {
  console.error(err);
  process.exit(1);
});
