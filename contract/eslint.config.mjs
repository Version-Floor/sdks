import { createConfig } from '@versionfloor/tooling/eslint';

export default [{ ignores: ['fixtures/**'] }, ...createConfig(import.meta.dirname)];
