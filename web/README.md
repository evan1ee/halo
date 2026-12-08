# Halo Web

Production-ready web client for the **Halo** ecosystem, built with **React + TypeScript + Vite**, **Tailwind CSS**, **Radix UI**, **Zustand**, **IndexedDB**, and **`matrix-js-sdk` + Rust Crypto WASM**.

## Quick Start

Requires **Node.js 22+** (see `.nvmrc`).

```bash
cd web
npm install
npm run dev
```

## Scripts

- `npm run dev` — Start Vite dev server on `http://localhost:5173`
- `npm run build` — Type-check (`tsc -b`) and build production bundle into `dist/`
- `npm run typecheck` — Run `tsc --noEmit`
- `npm run lint` — Run ESLint
- `npm test` — Run Vitest unit & component test suite
- `npm run test:e2e` — Run Playwright E2E tests against production preview

## Documentation

- [Architecture](./docs/ARCHITECTURE.md)
- [Design System](./docs/DESIGN_SYSTEM.md)
- [iOS ↔ Web Feature Matrix](./docs/FEATURE_MATRIX.md)
- [Security, Licensing & Testing](./docs/SECURITY_AND_TESTING.md)
