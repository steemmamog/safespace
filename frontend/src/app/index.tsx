import { useAuth, useClerk } from '@clerk/expo';
import { useHostedAuth } from '@clerk/expo/hosted-auth';
import Constants from 'expo-constants';
import * as Linking from 'expo-linking';
import { useState } from 'react';
import { Button, Text, View } from 'react-native';

// In development the backend runs on the same computer that serves the app.
const host = Constants.expoConfig?.hostUri?.split(':')[0];
const API_URL = `http://${host}:4000`;

export default function Home() {
  const { isLoaded, isSignedIn, getToken } = useAuth();
  const { signOut } = useClerk();
  const { startHostedAuth } = useHostedAuth();
  const [message, setMessage] = useState('');

  async function signIn() {
    try {
      const { createdSessionId, authSessionResult } = await startHostedAuth({
        redirectUrl: Linking.createURL('callback'),
      });
      if (!createdSessionId) setMessage(`Not signed in: ${authSessionResult?.type ?? 'not ready'}`);
    } catch (error) {
      setMessage(String(error));
    }
  }

  async function checkAccount() {
    try {
      const response = await fetch(`${API_URL}/auth/me`, {
        headers: { Authorization: `Bearer ${await getToken()}` },
      });
      setMessage(`${response.status} ${await response.text()}`);
    } catch (error) {
      setMessage(`Cannot reach ${API_URL}: ${String(error)}`);
    }
  }

  if (!isLoaded) return null;

  return (
    <View style={{ flex: 1, justifyContent: 'center', gap: 16, padding: 24 }}>
      {isSignedIn ? (
        <>
          <Button title="Check my account" onPress={checkAccount} />
          <Button title="Sign out" onPress={() => signOut()} />
        </>
      ) : (
        <Button title="Sign in with Google" onPress={signIn} />
      )}
      <Text style={{ textAlign: 'center' }}>{message}</Text>
    </View>
  );
}
