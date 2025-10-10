package repository

import (
	"database/sql"
	"fmt"

	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// Migration represents a database migration
type Migration struct {
	Version int
	Name    string
	Up      string
}

// GetMigrations returns all available migrations
func GetMigrations() []Migration {
	return []Migration{
		{
			Version: 1,
			Name:    "create_payments_table",
			Up: `
				CREATE TABLE IF NOT EXISTS payments (
					id SERIAL PRIMARY KEY,
					amount BIGINT NOT NULL CHECK (amount > 0),
					currency VARCHAR(3) NOT NULL,
					status VARCHAR(20) NOT NULL DEFAULT 'pending',
					processor_response JSONB,
					metadata JSONB,
					gcs_file_reference VARCHAR(500),
					created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
					updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
				);
				
				CREATE INDEX IF NOT EXISTS idx_payments_status ON payments (status);
				CREATE INDEX IF NOT EXISTS idx_payments_created_at ON payments (created_at);
				CREATE INDEX IF NOT EXISTS idx_payments_currency ON payments (currency);
				CREATE INDEX IF NOT EXISTS idx_payments_gcs_file ON payments (gcs_file_reference);
			`,
		},
		{
			Version: 2,
			Name:    "create_migrations_table",
			Up: `
				CREATE TABLE IF NOT EXISTS migrations (
					version INTEGER PRIMARY KEY,
					name VARCHAR(255) NOT NULL,
					applied_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
				);
			`,
		},
	}
}

// RunMigrations executes all pending migrations
func RunMigrations(db *sql.DB) error {
	// First, ensure migrations table exists
	if err := createMigrationsTable(db); err != nil {
		return fmt.Errorf("failed to create migrations table: %w", err)
	}

	migrations := GetMigrations()

	for _, migration := range migrations {
		applied, err := isMigrationApplied(db, migration.Version)
		if err != nil {
			return fmt.Errorf("failed to check migration %d: %w", migration.Version, err)
		}

		if applied {
			logging.Warn("migrations", fmt.Sprintf("Migration %d (%s) already applied, skipping", migration.Version, migration.Name), map[string]any{
				"migration_version": migration.Version,
				"migration_name":    migration.Name,
			})
			continue
		}

		logging.Info("migrations", fmt.Sprintf("Applying migration %d: %s", migration.Version, migration.Name), map[string]any{
			"migration_version": migration.Version,
			"migration_name":    migration.Name,
		})

		tx, err := db.Begin()
		if err != nil {
			return fmt.Errorf("failed to begin transaction for migration %d: %w", migration.Version, err)
		}

		// Execute migration
		if _, err := tx.Exec(migration.Up); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("failed to execute migration %d: %w", migration.Version, err)
		}

		// Record migration as applied
		if _, err := tx.Exec("INSERT INTO migrations (version, name) VALUES ($1, $2)", migration.Version, migration.Name); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("failed to record migration %d: %w", migration.Version, err)
		}

		if err := tx.Commit(); err != nil {
			return fmt.Errorf("failed to commit migration %d: %w", migration.Version, err)
		}

		logging.Info("migrations", fmt.Sprintf("Successfully applied migration %d: %s", migration.Version, migration.Name), map[string]any{
			"migration_version": migration.Version,
			"migration_name":    migration.Name,
		})
	}

	return nil
}

func createMigrationsTable(db *sql.DB) error {
	query := `
		CREATE TABLE IF NOT EXISTS migrations (
			version INTEGER PRIMARY KEY,
			name VARCHAR(255) NOT NULL,
			applied_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
		);
	`
	_, err := db.Exec(query)
	return err
}

func isMigrationApplied(db *sql.DB, version int) (bool, error) {
	var count int
	err := db.QueryRow("SELECT COUNT(*) FROM migrations WHERE version = $1", version).Scan(&count)
	if err != nil {
		return false, err
	}
	return count > 0, nil
}
