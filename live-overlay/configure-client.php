<?php

declare(strict_types=1);

/**
 * Normalise the ILIAS client configuration written by the base image entrypoint.
 *
 * Why this exists
 * ---------------
 * The srsolutions/ilias entrypoint renders public/data/<client>/client.ini.php
 * from a template on every container start. That template hardcodes the client
 * name to the client id ("default"), the language to "en" and the session to
 * 1800 seconds; it also never touches public/data/client.ini.php, the file the
 * setup CLI reads. The result on ecampus was:
 *
 *   - the running client showed "default" instead of the ABS name;
 *   - the client default language disagreed with the database setting (fr);
 *   - sessions expired after 30 minutes although the sheet asks for 60;
 *   - `php cli/setup.php status` read a stale setup client.ini (host
 *     localhost, user root, no password). It now reads the same file as the
 *     runtime; its is_installed metric stays false for a separate reason
 *     (public/data/config is counted as a second client), see README.md.
 *
 * This script runs from the start wrapper after the entrypoint and before
 * Apache. It only rewrites the keys it owns and preserves [db] and [system],
 * so the database credentials and the ids ILIAS generated during setup are
 * never regenerated. It is idempotent; a start that finds the values already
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
    $raw = @file_get_contents($path);
    if ($raw === false) {
        fail("cannot read {$path}");
    }
    $lines = preg_split("/\r\n|\n|\r/", $raw);
    if ($lines === false) {
        fail("cannot split {$path}");
    }
    return $lines;
}

function quoteIni(string $value): string
{
    if (preg_match('/^[A-Za-z0-9._@+-]+$/', $value) === 1) {
        return $value;
    }

    return '"' . str_replace(['\\', '"'], ['\\\\', '\\"'], $value) . '"';
}

/**
 * Apply the desired keys, preserving every other line and every [db] value.
 *
 * @param array<string, array<string, string>> $desired
 * @return list<string>
 */
function patchedLines(string $path, array $desired): array
{
    $lines = readLines($path);
    $section = '';
    $seen = [];

    foreach ($lines as $i => $line) {
        if (preg_match('/^\s*\[([^\]]+)\]\s*$/', $line, $match) === 1) {
            $section = strtolower(trim($match[1]));
            continue;
        }

        if (preg_match('/^\s*([A-Za-z0-9_.-]+)\s*=/', $line, $match) !== 1) {
            continue;
        }

        $key = strtolower($match[1]);
        if (!isset($desired[$section][$key])) {
            continue;
        }

        $indent = str_repeat(' ', strlen($line) - strlen(ltrim($line)));
        $lines[$i] = $indent . $match[1] . ' = ' . quoteIni($desired[$section][$key]);
        $seen[$section][$key] = true;
    }

    foreach ($desired as $sectionName => $keys) {
        foreach ($keys as $key => $value) {
            if (isset($seen[$sectionName][$key])) {
                continue;
            }

            $start = null;
            $end = null;
            foreach ($lines as $i => $line) {
                if (preg_match('/^\s*\[' . preg_quote($sectionName, '/') . '\]\s*$/i', $line) === 1) {
                    $start = $i;
                    continue;
                }
                if ($start !== null && preg_match('/^\s*\[[^\]]+\]\s*$/', $line) === 1) {
                    $end = $i;
                    break;
                }
            }

            if ($start === null) {
                $lines[] = '';
                $lines[] = '[' . $sectionName . ']';
                $lines[] = $key . ' = ' . quoteIni($value);
            } else {
                array_splice($lines, $end ?? count($lines), 0, [$key . ' = ' . quoteIni($value)]);
            }
        }
    }

    return $lines;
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
    fail("runtime client.ini not found at {$runtime} (did the entrypoint run?)");
}

$runtimeText = renderLines(patchedLines($runtime, $desired));

if ($checkOnly) {
    $drift = 0;

    if (@file_get_contents($runtime) !== $runtimeText) {
        fwrite(STDERR, "[client-ini] drift: {$runtime}\n");
        $drift++;
    }

    if (!is_file($setup) || @file_get_contents($setup) !== $runtimeText) {
        fwrite(STDERR, "[client-ini] drift: {$setup}\n");
        $drift++;
    }

    if ($drift > 0) {
        fwrite(STDERR, "[client-ini] {$drift} file(s) differ from the target\n");
        exit(1);
    }

    logLine('runtime and setup client.ini match the target');
    exit(0);
}

$changed = 0;

if (@file_get_contents($runtime) !== $runtimeText) {
    // The entrypoint regenerates this file at every start, so a backup of it
    // would only ever hold the template. The setup copy below is the one worth
    // keeping history for.
    writeAtomic($runtime, $runtimeText, false, $backupDir);
    logLine("updated {$runtime}");
    $changed++;
}

if (!is_file($setup) || @file_get_contents($setup) !== $runtimeText) {
    if (is_file($setup)) {
        writeAtomic($setup, $runtimeText, true, $backupDir);
    } else {
        writeAtomic($setup, $runtimeText, false, $backupDir);
    }
    logLine("updated {$setup}");
    $changed++;
}

if ($changed === 0) {
    logLine('client.ini already correct');
}
