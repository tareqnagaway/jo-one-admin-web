import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import dotenv from 'dotenv';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { defineConfig, loadEnv } from 'vite';

const root = path.dirname(fileURLToPath(import.meta.url));
const secretsPath = path.join(root, '..', 'مفاتيح سريه api');
if (fs.existsSync(secretsPath)) {
  dotenv.config({ path: secretsPath });
}
dotenv.config({ path: path.join(root, '.env') });
dotenv.config({ path: path.join(root, '.env.local') });

function envStr(key: string, mode: string) {
  const fromVite = loadEnv(mode, root, '');
  return process.env[key] ?? fromVite[key] ?? '';
}

export default defineConfig(({ mode }) => ({
  plugins: [react(), tailwindcss()],
  define: {
    'process.env.GEMINI_API_KEY': JSON.stringify(envStr('GEMINI_API_KEY', mode)),
    'import.meta.env.VITE_PAYPAL_CLIENT_ID': JSON.stringify(
      envStr('VITE_PAYPAL_CLIENT_ID', mode)
    ),
    'import.meta.env.VITE_SUPABASE_URL': JSON.stringify(
      envStr('VITE_SUPABASE_URL', mode)
    ),
    'import.meta.env.VITE_SUPABASE_ANON_KEY': JSON.stringify(
      envStr('VITE_SUPABASE_ANON_KEY', mode)
    ),
    'import.meta.env.VITE_MAPTILER_API_KEY': JSON.stringify(
      envStr('VITE_MAPTILER_API_KEY', mode)
    ),
    'import.meta.env.VITE_ADMIN_EMAILS': JSON.stringify(
      envStr('VITE_ADMIN_EMAILS', mode)
    ),
  },
  resolve: {
    alias: {
      '@': path.resolve(root, '.'),
    },
  },
  server: {
    hmr: process.env.DISABLE_HMR !== 'true',
  },
}));
