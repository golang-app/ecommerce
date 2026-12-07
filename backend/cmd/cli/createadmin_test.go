package main

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/matryer/is"
)

type fakeAdminCreator struct {
	calls    int
	email    string
	password string
	err      error
}

func (f *fakeAdminCreator) CreateAdmin(_ context.Context, email, password string) error {
	f.calls++
	f.email = email
	f.password = password
	return f.err
}

func runCreateAdmin(creator adminCreator, args ...string) (string, error) {
	cmd := newCreateAdminCmd(creator)
	out := &bytes.Buffer{}
	cmd.SetOut(out)
	cmd.SetErr(out)
	cmd.SetArgs(args)
	err := cmd.Execute()
	return out.String(), err
}

func TestCreateAdmin_PasswordFromFlag(t *testing.T) {
	is := is.New(t)
	t.Setenv("ADMIN_PASSWORD", "")
	creator := &fakeAdminCreator{}

	out, err := runCreateAdmin(creator, "--email", "ops@example.com", "--password", "S3cret!pass")

	is.NoErr(err)
	is.Equal(creator.calls, 1)
	is.Equal(creator.email, "ops@example.com")
	is.Equal(creator.password, "S3cret!pass")
	is.True(strings.Contains(out, "ops@example.com"))
	is.True(strings.Contains(out, "change"))
	is.True(!strings.Contains(out, "S3cret!pass")) // never echo the password
}

func TestCreateAdmin_PasswordFromEnv(t *testing.T) {
	is := is.New(t)
	t.Setenv("ADMIN_PASSWORD", "from-env-Pass1")
	creator := &fakeAdminCreator{}

	_, err := runCreateAdmin(creator, "--email", "ops@example.com")

	is.NoErr(err)
	is.Equal(creator.password, "from-env-Pass1")
}

func TestCreateAdmin_FlagWinsOverEnv(t *testing.T) {
	is := is.New(t)
	t.Setenv("ADMIN_PASSWORD", "from-env-Pass1")
	creator := &fakeAdminCreator{}

	_, err := runCreateAdmin(creator, "--email", "ops@example.com", "--password", "from-flag-Pass1")

	is.NoErr(err)
	is.Equal(creator.password, "from-flag-Pass1")
}

func TestCreateAdmin_RequiresEmail(t *testing.T) {
	is := is.New(t)
	t.Setenv("ADMIN_PASSWORD", "from-env-Pass1")
	creator := &fakeAdminCreator{}

	_, err := runCreateAdmin(creator)

	is.True(err != nil)
	is.Equal(creator.calls, 0)
}

func TestCreateAdmin_RequiresPassword(t *testing.T) {
	is := is.New(t)
	t.Setenv("ADMIN_PASSWORD", "")
	creator := &fakeAdminCreator{}

	_, err := runCreateAdmin(creator, "--email", "ops@example.com")

	is.True(err != nil)
	is.True(strings.Contains(err.Error(), "ADMIN_PASSWORD"))
	is.Equal(creator.calls, 0)
}

func TestCreateAdmin_PropagatesCreatorError(t *testing.T) {
	is := is.New(t)
	t.Setenv("ADMIN_PASSWORD", "")
	boom := errors.New("invalid email")
	creator := &fakeAdminCreator{err: boom}

	_, err := runCreateAdmin(creator, "--email", "nope", "--password", "S3cret!pass")

	is.True(errors.Is(err, boom))
}
