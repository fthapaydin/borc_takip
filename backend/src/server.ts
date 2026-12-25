import { createApp } from './app.ts';
import { configFromEnv } from './config.ts';
import { Database } from './db.ts';
import { brandName } from './lib/brand.ts';
import { productionMailer } from './lib/mailer.ts';

const config = configFromEnv(process.env);
const mailer = productionMailer(process.env.MAIL_PROVIDER);
const database = new Database(config.databaseUrl);
const server = createApp({ config, database, mailer, brand: brandName() }).listen(config.port, () => {
  console.log(`Sunucu ${config.port} portunda.`);
});
for (const signal of ['SIGINT', 'SIGTERM'] as const) {
  process.once(signal, () => server.close(() => void database.close().then(() => process.exit(0))));
}
