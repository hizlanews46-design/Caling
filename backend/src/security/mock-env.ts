// Must be imported before any module that reads src/config/env.js so Jest tests
// run cleanly against the built-in in-memory Prisma/Redis mocks without TCP calls.
process.env.DATABASE_URL = "mock://memory";
process.env.REDIS_URL = "mock://memory";
process.env.LOG_LEVEL = "silent";
