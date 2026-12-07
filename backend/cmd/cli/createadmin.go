package main

import (
	"context"
	"errors"
	"fmt"
	"os"

	"github.com/spf13/cobra"
)

// adminCreator is the slice of auth's AdminAuth service the command needs.
type adminCreator interface {
	CreateAdmin(ctx context.Context, email, password string) error
}

// adminPasswordEnv is the environment variable the password is read from
// when --password is not given. Prefer it: command-line arguments are
// visible to other users of the machine (ps) and end up in shell history.
const adminPasswordEnv = "ADMIN_PASSWORD"

func newCreateAdminCmd(admins adminCreator) *cobra.Command {
	var email, password string

	cmd := &cobra.Command{
		Use:   "create-admin",
		Short: "create (or reset) an admin account without loading demo data",
		Long: `Create an admin account that can sign in to /admin.

The password is read from --password or, preferably, from the ` + adminPasswordEnv + `
environment variable. The admin must change the password on first login.

If an admin with this email already exists, its password is reset and the
change-password requirement is set again.`,
		Example:      `  ADMIN_PASSWORD='a-strong-passphrase' cli create-admin --email you@example.com`,
		Args:         cobra.NoArgs,
		SilenceUsage: true, // runtime errors (bad email, DB down) are not usage mistakes
		RunE: func(cmd *cobra.Command, args []string) error {
			if email == "" {
				return errors.New("--email is required")
			}
			if password == "" {
				password = os.Getenv(adminPasswordEnv)
			}
			if password == "" {
				return fmt.Errorf("a password is required: set %s or pass --password", adminPasswordEnv)
			}

			if err := admins.CreateAdmin(cmd.Context(), email, password); err != nil {
				return fmt.Errorf("create admin: %w", err)
			}

			cmd.Printf("Admin %s is ready. Sign in at /admin; the password must be changed on first login.\n", email)
			return nil
		},
	}

	cmd.Flags().StringVar(&email, "email", "", "email address of the admin (required)")
	cmd.Flags().StringVar(&password, "password", "", "password (defaults to $"+adminPasswordEnv+"; prefer the environment variable)")

	return cmd
}
