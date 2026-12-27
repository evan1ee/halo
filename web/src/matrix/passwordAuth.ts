import { MatrixError, type MatrixClient } from 'matrix-js-sdk';

/** The server wants proof of who is asking before it does what was requested. */
export function isAuthChallenge(err: unknown): err is MatrixError {
  return err instanceof MatrixError && err.httpStatus === 401 && Array.isArray(err.data?.flows);
}

/** Whether the account password alone is enough proof. */
export function acceptsPassword(challenge: MatrixError): boolean {
  const flows = challenge.data.flows as Array<{ stages?: string[] }>;
  return flows.some(({ stages }) => Array.isArray(stages) && stages.length === 1 && stages[0] === 'm.login.password');
}

export function passwordAuth(client: MatrixClient, challenge: MatrixError, password: string) {
  return {
    type: 'm.login.password',
    identifier: { type: 'm.id.user', user: client.getSafeUserId() },
    password,
    session: challenge.data.session as string,
  };
}
