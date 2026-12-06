package main

import (
	"testing"
	"time"

	"github.com/ardanlabs/conf"
	"github.com/matryer/is"
)

func TestPostgresConfig_ConnectionString(t *testing.T) {
	is := is.New(t)

	cfg := postgresConfig{
		User:     "user1",
		Password: "secretpassword",
		Host:     "db.example.com",
		Port:     5432,
		Db:       "mydb",
		SSLMode:  "require",
	}

	conn := cfg.connectionString()
	is.Equal(conn, "host=db.example.com port=5432 user=user1 password=secretpassword dbname=mydb sslmode=require")

	// Default fallback to sslmode=disable when empty
	cfgDefault := postgresConfig{
		User: "user2",
		Host: "localhost",
		Port: 5432,
		Db:   "mydb",
	}
	is.Equal(cfgDefault.connectionString(), "host=localhost port=5432 user=user2 dbname=mydb sslmode=disable")
}

func TestPostgresConfig_Defaults(t *testing.T) {
	is := is.New(t)

	var cfg config
	err := conf.Parse([]string{}, "", &cfg)
	is.NoErr(err)

	is.Equal(cfg.Postgres.SSLMode, "disable")
	is.Equal(cfg.Postgres.MaxOpenConns, 25)
	is.Equal(cfg.Postgres.MaxIdleConns, 25)
	is.Equal(cfg.Postgres.ConnMaxLifetime, 15*time.Minute)
	is.Equal(cfg.Postgres.ConnMaxIdleTime, 5*time.Minute)
}

func TestStorageConfig_Defaults(t *testing.T) {
	is := is.New(t)

	var cfg config
	err := conf.Parse([]string{}, "", &cfg)
	is.NoErr(err)

	is.Equal(cfg.StorageBackend, "disk")
	is.Equal(cfg.S3Region, "us-east-1")
	is.Equal(cfg.S3ForcePathStyle, false)
}

func TestConfig_PProfDefaults(t *testing.T) {
	is := is.New(t)

	var cfg config
	err := conf.Parse([]string{}, "", &cfg)
	is.NoErr(err)

	is.Equal(cfg.PProfEnabled, false)
}

func TestPaymentGatewayConfig_Defaults(t *testing.T) {
	is := is.New(t)

	var cfg config
	err := conf.Parse([]string{}, "", &cfg)
	is.NoErr(err)

	is.Equal(cfg.PaymentGateway, "fakestripe")
	is.Equal(cfg.StripeSecretKey, "")
	is.Equal(cfg.StripePublishableKey, "")
}

func TestConfig_S3AndPProfEnvNames(t *testing.T) {
	is := is.New(t)

	t.Setenv("STORAGE_S3_BUCKET", "my-bucket")
	t.Setenv("STORAGE_S3_REGION", "eu-west-1")
	t.Setenv("STORAGE_S3_ENDPOINT", "https://s3.example.com")
	t.Setenv("STORAGE_S3_ACCESS_KEY", "AKIAIOSFODNN7EXAMPLE")
	t.Setenv("STORAGE_S3_SECRET_KEY", "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY")
	t.Setenv("STORAGE_S3_CDN_URL", "https://cdn.example.com")
	t.Setenv("STORAGE_S3_FORCE_PATH_STYLE", "true")
	t.Setenv("PPROF_ENABLED", "true")

	var cfg config
	err := conf.Parse([]string{}, "", &cfg)
	is.NoErr(err)

	is.Equal(cfg.S3Bucket, "my-bucket")
	is.Equal(cfg.S3Region, "eu-west-1")
	is.Equal(cfg.S3Endpoint, "https://s3.example.com")
	is.Equal(cfg.S3AccessKey, "AKIAIOSFODNN7EXAMPLE")
	is.Equal(cfg.S3SecretKey, "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY")
	is.Equal(cfg.S3CDNURL, "https://cdn.example.com")
	is.Equal(cfg.S3ForcePathStyle, true)
	is.Equal(cfg.PProfEnabled, true)
}

func TestConfig_AppDemo(t *testing.T) {
	is := is.New(t)

	// Default: false
	var cfg config
	err := conf.Parse([]string{}, "", &cfg)
	is.NoErr(err)
	is.Equal(cfg.AppDemo, false)

	// Environment variable APP_DEMO=true
	t.Setenv("APP_DEMO", "true")
	var cfgEnv config
	err = conf.Parse([]string{}, "", &cfgEnv)
	is.NoErr(err)
	is.Equal(cfgEnv.AppDemo, true)
}
