const { createClient } = require('@supabase/supabase-js');

const developmentPhone = '+923154796657';
const supabaseUrl = process.env.SUPABASE_URL;
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
const developmentPassword = process.env.SERVLY_DEV_USER_PASSWORD;

class ConfigurationError extends Error {}

function requireEnvironmentValue(name, value) {
  if (value?.trim()) {
    return value.trim();
  }

  throw new ConfigurationError(`Missing required environment variable: ${name}`);
}

async function findUserByPhone(supabase) {
  const perPage = 1000;

  for (let page = 1; ; page += 1) {
    const { data, error } = await supabase.auth.admin.listUsers({
      page,
      perPage,
    });

    if (error) {
      throw error;
    }

    const user = data.users.find(({ phone }) => phone === developmentPhone);

    if (user || data.users.length < perPage) {
      return user ?? null;
    }
  }
}

async function main() {
  const url = requireEnvironmentValue('SUPABASE_URL', supabaseUrl);
  const key = requireEnvironmentValue(
    'SUPABASE_SERVICE_ROLE_KEY',
    serviceRoleKey,
  );
  const password = requireEnvironmentValue(
    'SERVLY_DEV_USER_PASSWORD',
    developmentPassword,
  );

  const supabase = createClient(url, key, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  });

  const existingUser = await findUserByPhone(supabase);

  if (existingUser) {
    console.log('Development user already exists.');
    console.log(`UID:\n${existingUser.id}`);
    return;
  }

  const { data, error } = await supabase.auth.admin.createUser({
    phone: developmentPhone,
    password,
    phone_confirm: true,
  });

  if (error || !data.user) {
    const userCreatedConcurrently = await findUserByPhone(supabase);

    if (userCreatedConcurrently) {
      console.log('Development user already exists.');
      console.log(`UID:\n${userCreatedConcurrently.id}`);
      return;
    }

    throw error ?? new Error('Supabase did not return the created user.');
  }

  console.log('Development user created.');
  console.log(`UID:\n${data.user.id}`);
}

main().catch((error) => {
  console.error(
    error instanceof ConfigurationError
      ? error.message
      : 'Unable to create the development user.',
  );
  process.exitCode = 1;
});
