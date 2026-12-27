import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  output: 'static',
  trailingSlash: 'always',
  outDir: '../dist',
  cacheDir: '../cache',
  integrations: [starlight({
    title: 'WRECKSHOP',
    sidebar: [
      { label: 'Home', link: '/' },
      { label: 'Guides', items: [{ autogenerate: { directory: 'guides' } }] },
    ],
  })],
  vite: { plugins: [tailwindcss()] },
});
