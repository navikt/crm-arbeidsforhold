import '@testing-library/jest-dom/vitest';
import { cleanup } from '@testing-library/react';
import { afterEach } from 'vitest';

(globalThis as typeof globalThis & { AKSEL_NO_EXIT_ANIMATIONS: boolean }).AKSEL_NO_EXIT_ANIMATIONS = true;
afterEach(cleanup);
