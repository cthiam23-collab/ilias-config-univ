<?php

declare(strict_types=1);

/**
 * Normalise the ILIAS client configuration written by the base image entrypoint.
 *
 * Extended version of the live-overlay configure-client.php.
 * Adds the [security] and [sso] sections from the prepared configuration set,
 * and keeps all existing [client], [language], [session], [log] keys.
 *
 * Why this exists
 * ---------------
 * The srsolutions/ilias entrypoint renders public/data/<client>/client.ini.php
 * from a template on every container start. That template hardcodes values
 * and never writes the security or SSO sections. This script normalises them
 * on every start so the live image always reflects the ABS configuration.
 *
 * It only rewrites the keys it owns and preserves [db] and [system],
 * so database credentials and IDs ILIAS generated during setup are never
 * regenerated. It is idempotent; a start that finds the values already
 * correct writes nothing.
 *
 * Usage: php configure-client.php [--check]
 *   --check  write nothing; exit 1 when the live files differ from the target.
 */

const DEFAULT_NAME = 'ABS University Business School - eCampus';
const DEFAULT_DESCRIPTION = "Plateforme eLearning de l'ABS University Business School";
const DEFAULT_LANGUAGE = 'fr';
const DEFAULT_SESSION = '3600';
const DEFAULT_SUPPORT = 'support@abs-univ.com';

/* --- Security (matching ilias-setup-roles.sql Section 8) --- */
const SEC_PASSWORD_MIN_LENGTH = '8';
const SEC_PASSWORD_REQUIRE_UPPERCASE = '1';
const SEC_PASSWORD_REQUIRE_LOWERCASE = '1';
const SEC_PASSWORD_REQUIRE_NUMBER = '1';
const SEC_LOGIN_LOCKOUT_ATTEMPTS = '5';
const SEC_LOGIN_LOCKOUT_TIME = '900';

/* --- SSO / SAML --- */
const SSO_ENABLED = '0';
const SSO_SAML_IDP_METADATA_URL = '';
const SSO_SAML_SP_ENTITY_ID = 'https://www.ecampus.abs-univ.com/login.php';

$appDir = rtrim(getenv('ILIAS_APP_DIR') ?: '/var/www/html', '/');
$dataDir = rtrim(
    getenv('ILIAS_DATA_PATH') ?: ($appDir . '/public/data'),
    '/'
);
$clientId = getenv('ILIAS_CLIENT_NAME') ?: (getenv('ILIAS_CLIENT') ?: 'default');
$runtime = $dataDir . '/' . $clientId . '/client.ini.php';
$setup = $dataDir . '/client.ini.php';
// Keep backups inside the client directory: ILIAS 11's ClientIdReadObjective
// treats every directory directly under public/data as a candidate client.
$backupDir = $dataDir . '/' . $clientId . '/client-ini-backups';

$desired = [
    'client' => [
        'name' => getenv('ILIAS_CLIENT_DISPLAY_NAME') ?: DEFAULT_NAME,
        'description' => getenv('ILIAS_CLIENT_LONG_DESCRIPTION') ?: DEFAULT_DESCRIPTION,
        'access' => '1',
    ],
    'language' => [
        'default' => getenv('ILIAS_DEFAULT_LANGUAGE') ?: DEFAULT_LANGUAGE,
    ],
    'session' => [
        'expire' => getenv('ILIAS_SESSION_LIFETIME') ?: DEFAULT_SESSION,
    ],
    'log' => [
        'error_recipient' => getenv('ILIAS_SUPPORT_EMAIL') ?: DEFAULT_SUPPORT,
    ],
    'security' => [
        'password_min_length' => getenv('SEC_PASSWORD_MIN_LENGTH') ?: SEC_PASSWORD_MIN_LENGTH,
        'password_require_uppercase' => getenv('SEC_PASSWORD_REQUIRE_UPPERCASE') ?: SEC_PASSWORD_REQUIRE_UPPERCASE,
        'password_require_lowercase' => getenv('SEC_PASSWORD_REQUIRE_LOWERCASE') ?: SEC_PASSWORD_REQUIRE_LOWERCASE,
        'password_require_number' => getenv('SEC_PASSWORD_REQUIRE_NUMBER') ?: SEC_PASSWORD_REQUIRE_NUMBER,
        'login_lockout_attempts' => getenv('SEC_LOGIN_LOCKOUT_ATTEMPTS') ?: SEC_LOGIN_LOCKOUT_ATTEMPTS,
        'login_lockout_time' => getenv('SEC_LOGIN_LOCKOUT_TIME') ?: SEC_LOGIN_LOCKOUT_TIME,
    ],
    'sso' => [
        'enabled' => getenv('SSO_ENABLED') ?: SSO_ENABLED,
        'saml_idp_metadata_url' => getenv('SSO_SAML_IDP_METADATA_URL') ?: SSO_SAML_IDP_METADATA_URL,
        'saml_sp_entity_id' => getenv('SSO_SAML_SP_ENTITY_ID') ?: SSO_SAML_SP_ENTITY_ID,
    ],
];

$checkOnly = in_array('--check', $argv ?? [], true);

function fail(string $message): never
{
    fwrite(STDERR, '[client-ini] ERROR: ' . $message . "\n");
    exit(1);
}

function logLine(string $message): void
{
    fwrite(STDOUT, '[client-ini] ' . $message . "\n");
}

/** @return list<string> */
function readLines(string $path): array
{
    $raw = @file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
    return $raw === false ? [] : $raw;
}

/** @return array<string, array<string, string>> */
function parseSections(array $lines): array
{
    $sections = [];
    $current = null;
    foreach ($lines as $raw) {
        $line = trim($raw);
        if ($line === '' || str_starts_with($line, ';') || str_starts_with($line, '#')) {
            continue;
        }
        if (preg_match('/^\[([^\]]+)\]/', $line, $m)) {
            $current = $m[1];
            if (!isset($sections[$current])) {
                $sections[$current] = [];
            }
            continue;
        }
        if ($current !== null && str_contains($line, '=')) {
            [$k, $v] = explode('=', $line, 2);
            $sections[$current][trim($k)] = trim($v);
        }
    }
    return $sections;
}

function quoteIni(string $value): string
{
    if (preg_match('/^[A-Za-z0-9_.:-]+$/', $value)) {
        return $value;
    }
    return '"' . str_replace('"', '\"', $value) . '"';
}

/**
 * Merge desired values into existing lines, creating missing sections.
 * Returns the new lines and whether anything changed.
 */
function mergeIntoLines(array $lines, array $desired): array
{
    $sections = parseSections($lines);
    $changed = false;
    $out = [];

    // Preserve existing section order; append new sections at the end.
    $sectionOrder = [];
    foreach ($sections as $name => $keys) {
        $sectionOrder[$name] = $keys;
    }
    foreach (array_keys($desired) as $name) {
        if (!isset($sectionOrder[$name])) {
            $sectionOrder[$name] = [];
        }
    }

    foreach ($sectionOrder as $name => $keys) {
        $targetKeys = $desired[$name] ?? [];
        $merged = $keys;
        $sectionChanged = false;
        foreach ($targetKeys as $key => $value) {
            if (!array_key_exists($key, $merged)) {
                $merged[$key] = $value;
                $sectionChanged = true;
            } elseif ($merged[$key] !== $value) {
                $merged[$key] = $value;
                $sectionChanged = true;
            }
        }
        if ($sectionChanged) {
            $changed = true;
        }
        $out[] = '[' . $name . ']';
        foreach ($merged as $key => $value) {
            $out[] = $key . ' = ' . quoteIni($value);
        }
        $out[] = '';
    }

    return [$out, $changed];
}

function renderLines(array $lines): string
{
    $text = implode("\n", $lines);
    if (!str_ends_with($text, "\n")) {
        $text .= "\n";
    }
    return $text;
}

function pruneBackups(string $dir, int $keep = 5): void
{
    $files = glob($dir . '/*.bak');
    if ($files === false || count($files) <= $keep) {
        return;
    }
    sort($files, SORT_STRING);
    foreach (array_slice($files, 0, count($files) - $keep) as $old) {
        @unlink($old);
    }
}

function writeAtomic(string $path, string $content, bool $backup, string $backupDir): void
{
    if ($backup) {
        if (!is_dir($backupDir) && !@mkdir($backupDir, 0750, true) && !is_dir($backupDir)) {
            fail("cannot create {$backupDir}");
        }
        $archive = $backupDir . '/' . basename($path) . '.' . gmdate('Ymd\THis\Z') . '.bak';
        if (!@copy($path, $archive)) {
            fail("cannot back up {$path} to {$archive}");
        }
        pruneBackups($backupDir);
    }

    $tmp = $path . '.tmp.' . getmypid();
    if (@file_put_contents($tmp, $content) === false) {
        fail("cannot write {$tmp}");
    }
    @chmod($tmp, 0640);
    @chown($tmp, 'www-data');
    @chgrp($tmp, 'www-data');
    if (!@rename($tmp, $path)) {
        @unlink($tmp);
        fail("cannot replace {$path}");
    }
    @chown($path, 'www-data');
    @chgrp($path, 'www-data');
}

if (!is_file($runtime)) {
    fail("runtime client.ini not found at {$runtime}");
}

$runtimeLines = readLines($runtime);
[$runtimeMerged, $runtimeChanged] = mergeIntoLines($runtimeLines, $desired);

if ($runtimeChanged) {
    if ($checkOnly) {
        fwrite(STDERR, "[client-ini] --check: {$runtime} differs from target\n");
        exit(1);
    }
    writeAtomic($runtime, renderLines($runtimeMerged), true, $backupDir);
    logLine("updated {$runtime}");
} else {
    logLine("{$runtime} already matches target");
}

// Sync the setup copy so cli/setup.php reads the same values.
if (is_file($setup)) {
    $setupLines = readLines($setup);
    [$setupMerged, $setupChanged] = mergeIntoLines($setupLines, $desired);
    if ($setupChanged) {
        if ($checkOnly) {
            fwrite(STDERR, "[client-ini] --check: {$setup} differs from target\n");
            exit(1);
        }
        writeAtomic($setup, renderLines($setupMerged), true, $backupDir);
        logLine("updated {$setup}");
    } else {
        logLine("{$setup} already matches target");
    }
} elseif ($runtimeChanged || !$checkOnly) {
    // Setup copy missing: mirror the runtime copy so setup CLI works.
    $content = renderLines($runtimeMerged);
    if ($checkOnly) {
        fwrite(STDERR, "[client-ini] --check: {$setup} missing\n");
        exit(1);
    }
    writeAtomic($setup, $content, false, $backupDir);
    logLine("created {$setup} from runtime");
}

if ($checkOnly) {
    logLine("all files match target");
    exit(0);
}

logLine("client.ini normalisation complete");
