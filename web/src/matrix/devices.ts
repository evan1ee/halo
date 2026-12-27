import { MatrixError, type MatrixClient } from 'matrix-js-sdk';

export type DeviceTrust = 'verified' | 'unverified' | 'unknown';

export interface ManagedDevice {
  deviceId: string;
  displayName: string;
  lastSeenTs?: number;
  isCurrent: boolean;
  trust: DeviceTrust;
}

export async function listManagedDevices(client: MatrixClient): Promise<ManagedDevice[]> {
  const userId = client.getUserId() ?? '';
  const currentDeviceId = client.getDeviceId() ?? '';
  const response = await client.getDevices();
  const crypto = client.getCrypto();

  const devices: ManagedDevice[] = [];
  for (const device of response.devices ?? []) {
    let trust: DeviceTrust = 'unknown';
    if (crypto && userId) {
      try {
        const status = await crypto.getDeviceVerificationStatus(userId, device.device_id);
        if (status) {
          trust = status.isVerified() ? 'verified' : 'unverified';
        }
      } catch {
        trust = 'unknown';
      }
    }
    devices.push({
      deviceId: device.device_id,
      displayName: device.display_name?.trim() || device.device_id,
      lastSeenTs: device.last_seen_ts,
      isCurrent: device.device_id === currentDeviceId,
      trust,
    });
  }

  devices.sort((a, b) => {
    if (a.isCurrent !== b.isCurrent) return a.isCurrent ? -1 : 1;
    const tsDiff = (b.lastSeenTs ?? 0) - (a.lastSeenTs ?? 0);
    if (tsDiff !== 0) return tsDiff;
    return a.deviceId.localeCompare(b.deviceId);
  });

  return devices;
}

export async function renameDevice(
  client: MatrixClient,
  deviceId: string,
  displayName: string,
): Promise<void> {
  const trimmed = displayName.trim();
  if (!trimmed) {
    throw new Error('Device name cannot be empty.');
  }
  if (trimmed.length > 255) {
    throw new Error('Device name must be 255 characters or fewer.');
  }
  await client.setDeviceDetails(deviceId, { display_name: trimmed });
}

function isUiaaChallenge(err: unknown): err is MatrixError {
  return err instanceof MatrixError && err.httpStatus === 401 && Array.isArray(err.data?.flows);
}

function acceptsPasswordFlow(err: MatrixError): boolean {
  const flows = err.data.flows as Array<{ stages?: string[] }>;
  return flows.some((flow) => Array.isArray(flow.stages) && flow.stages.length === 1 && flow.stages[0] === 'm.login.password');
}

export async function signOutDevice(
  client: MatrixClient,
  deviceId: string,
  password?: string,
): Promise<{ needsPassword: boolean }> {
  if (deviceId === client.getDeviceId()) {
    throw new Error('Use Sign Out at the bottom of Settings to sign out of this browser.');
  }

  try {
    await client.deleteDevice(deviceId);
    return { needsPassword: false };
  } catch (err) {
    if (!isUiaaChallenge(err)) throw err;
    if (!acceptsPasswordFlow(err)) {
      throw new Error('Your homeserver requires re-authentication on its account page to remove devices.', { cause: err });
    }
    if (!password) {
      return { needsPassword: true };
    }
    const auth = {
      type: 'm.login.password',
      session: err.data.session as string,
      identifier: { type: 'm.id.user', user: client.getSafeUserId() },
      password,
    };
    await client.deleteDevice(deviceId, auth);
    return { needsPassword: false };
  }
}
