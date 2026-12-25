import { migrate } from '../src/migrate.ts';

const { MIGRATION_DATABASE_URL, API_DB_PASSWORD } = process.env;
if (!MIGRATION_DATABASE_URL || !API_DB_PASSWORD) throw new Error('MIGRATION_DATABASE_URL ve API_DB_PASSWORD gerekli.');
const applied = await migrate(MIGRATION_DATABASE_URL, API_DB_PASSWORD);
console.log(applied.length ? `Uygulandı: ${applied.join(', ')}` : 'Yeni migration yok.');
