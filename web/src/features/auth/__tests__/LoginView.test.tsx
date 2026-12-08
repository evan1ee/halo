import { describe, expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { LoginView } from '../LoginView';

describe('LoginView', () => {
  it('renders homeserver presets and validates required fields', async () => {
    const user = userEvent.setup();
    render(<LoginView />);

    expect(screen.getByRole('heading', { name: /sign in to halo/i })).toBeInTheDocument();

    const localBtn = screen.getByRole('button', { name: /local synapse/i });
    await user.click(localBtn);

    const hsInput = screen.getByLabelText(/homeserver/i) as HTMLInputElement;
    expect(hsInput.value).toBe('http://127.0.0.1:8008');

    const submit = screen.getByRole('button', { name: /^sign in$/i });
    await user.click(submit);

    expect(await screen.findByRole('alert')).toHaveTextContent(/please fill in/i);
  });
});
