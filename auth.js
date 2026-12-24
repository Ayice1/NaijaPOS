
// NaijaPOS account registration and login

async function registerUser(email, password, businessName) {
  const { data, error } = await supabaseClient.auth.signUp({
    email,
    password
  });

  if (error) throw error;

  if (!data.user) {
    throw new Error("Account registration failed.");
  }

  const { error: businessError } = await supabaseClient
    .from("businesses")
    .insert({
      name: businessName,
      owner_id: data.user.id
    });

  if (businessError) {
    throw businessError;
  }

  return data;
}

async function loginUser(email, password) {
  const { data, error } = await supabaseClient.auth.signInWithPassword({
    email,
    password
  });

  if (error) throw error;

  return data;
}

async function logoutUser() {
  const { error } = await supabaseClient.auth.signOut();

  if (error) throw error;
  return true;
}

async function getCurrentUser() {
  const { data, error } = await supabaseClient.auth.getUser();

  if (error) throw error;

  return data.user;
}
