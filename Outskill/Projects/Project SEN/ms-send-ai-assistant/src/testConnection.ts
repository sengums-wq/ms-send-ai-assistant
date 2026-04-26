import { supabase } from './lib/supabase';

async function testConnection() {
  const { error } = await supabase.auth.getSession();
  if (error) {
    console.error('Connection failed:', error.message);
  } else {
    console.log('Supabase connected successfully!');
  }
}

testConnection();
