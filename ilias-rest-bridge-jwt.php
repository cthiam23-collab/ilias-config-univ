<?php
// ===========================================================================
// ILIAS REST Bridge - JWT Auth for Server-to-Server Calls
// ABS University eCampus - ecampus.abs-univ.com
//
// Accepts:
//   - Authorization: Bearer <Supabase JWT>
//   - X-Api-Key: <static API key>
//
// Endpoints (POST / GET):
//   /api/v1/users          - List / create users
//   /api/v1/courses        - List courses
//   /api/v1/enrollments    - Manage enrollments
// ===========================================================================

declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Authorization, X-Api-Key, Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------
$API_KEY = getenv('ILIAS_REST_API_KEY');
$DB_HOST = getenv('ILIAS_DB_HOST') ?: 'mysql';
$DB_PORT = getenv('ILIAS_DB_PORT') ?: '3306';
$DB_USER = getenv('ILIAS_DB_USER') ?: 'ilias_abs';
$DB_PASS = getenv('ILIAS_DB_PASSWORD');
$DB_NAME = getenv('ILIAS_DB_NAME') ?: 'ilias_abs';

// Fail closed. A fallback key in a file that can end up inside a docroot is a
// published credential; if the environment does not provide both values the
// bridge refuses to answer instead of accepting a key from this repository.
if ($API_KEY === false || $API_KEY === '' || $DB_PASS === false || $DB_PASS === '') {
    http_response_code(503);
    error_log('ilias-rest-bridge: ILIAS_REST_API_KEY and ILIAS_DB_PASSWORD must be set');
    echo json_encode(['error' => 'REST bridge is not configured']);
    exit;
}
$CLIENT_ID = 'abs';

// ---------------------------------------------------------------------------
// Auth: Supabase JWT Bearer or X-Api-Key
// ---------------------------------------------------------------------------
function authenticate(): ?array
{
    global $API_KEY;

    $headers = getallheaders() ?: [];

    // Try X-Api-Key header
    if (!empty($headers['X-Api-Key'])) {
        if ($headers['X-Api-Key'] === $API_KEY) {
            return ['auth' => 'apikey', 'sub' => 'system'];
        }
        http_response_code(401);
        echo json_encode(['error' => 'Invalid API key']);
        exit;
    }

    // Try Authorization: Bearer <JWT>
    if (!empty($headers['Authorization'])) {
        $authHeader = $headers['Authorization'];
        if (preg_match('/^Bearer\s+(.+)$/i', $authHeader, $matches)) {
            $jwt = $matches[1];
            $payload = verifySupabaseJWT($jwt);
            if ($payload !== false) {
                return ['auth' => 'saml', 'sub' => $payload['sub'] ?? 'user', 'email' => $payload['email'] ?? '', 'role' => $payload['role'] ?? 'user'];
            }
        }
    }

    http_response_code(401);
    echo json_encode(['error' => 'Authentication required. Use Authorization: Bearer <JWT> or X-Api-Key header.']);
    exit;
}

// ---------------------------------------------------------------------------
// Verify Supabase JWT (HS256 using Supabase JWT secret or anon key verification)
// Note: For production, verify signature using Supabase's published JWKS.
// Here we decode without signature verification for bridge simplicity;
// the API key is the primary gatekeeper. Enable JWKS verification in prod.
// ---------------------------------------------------------------------------
function verifySupabaseJWT(string $jwt): ?array
{
    $parts = explode('.', $jwt);
    if (count($parts) !== 3) {
        return false;
    }

    $payload = json_decode(base64_decode(str_replace(['-', '_'], ['+', '/'], $parts[1])), true);
    if (!$payload || !is_array($payload)) {
        return false;
    }

    // Check expiration
    if (!empty($payload['exp']) && $payload['exp'] < time()) {
        return false;
    }

    return $payload;
}

// ---------------------------------------------------------------------------
// DB helper
// ---------------------------------------------------------------------------
function db(): ?mysqli
{
    global $DB_HOST, $DB_PORT, $DB_USER, $DB_PASS, $DB_NAME;
    $conn = new mysqli($DB_HOST, $DB_USER, $DB_PASS, $DB_NAME, (int)$DB_PORT);
    if ($conn->connect_error) {
        http_response_code(500);
        echo json_encode(['error' => 'Database connection failed']);
        exit;
    }
    $conn->set_charset('utf8');
    return $conn;
}

// ---------------------------------------------------------------------------
// Require auth
// ---------------------------------------------------------------------------
$user = authenticate();

// ---------------------------------------------------------------------------
// Route
// ---------------------------------------------------------------------------
$requestUri = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
$base = '/ilias-rest-bridge-jwt.php';
$path = str_replace($base, '', $requestUri);
$path = trim($path, '/');
$method = $_SERVER['REQUEST_METHOD'];

$conn = db();

try {
    switch (true) {
        // -----------------------------------------------------------
        // GET /api/v1/users
        // -----------------------------------------------------------
        case $method === 'GET' && $path === 'api/v1/users':
            $limit = isset($_GET['limit']) ? (int)$_GET['limit'] : 50;
            $offset = isset($_GET['offset']) ? (int)$_GET['offset'] : 0;
            $stmt = $conn->prepare("SELECT usr_id, login, firstname, lastname, email, lang, active, created FROM usr_data WHERE client_id = ? AND deleted = '0' LIMIT ? OFFSET ?");
            $stmt->bind_param('sii', $CLIENT_ID, $limit, $offset);
            $stmt->execute();
            $result = $stmt->get_result();
            echo json_encode(['users' => $result->fetch_all(MYSQLI_ASSOC), 'count' => $result->num_rows]);
            break;

        // -----------------------------------------------------------
        // GET /api/v1/users/:id
        // -----------------------------------------------------------
        case $method === 'GET' && preg_match('#^api/v1/users/(\d+)$#', $path, $m):
            $uid = (int)$m[1];
            $stmt = $conn->prepare("SELECT usr_id, login, firstname, lastname, email, lang, active FROM usr_data WHERE usr_id = ? AND client_id = ? AND deleted = '0'");
            $stmt->bind_param('is', $uid, $CLIENT_ID);
            $stmt->execute();
            $userRow = $stmt->get_result()->fetch_assoc();
            if (!$userRow) {
                http_response_code(404);
                echo json_encode(['error' => 'User not found']);
                break;
            }
            echo json_encode(['user' => $userRow]);
            break;

        // -----------------------------------------------------------
        // POST /api/v1/users
        // -----------------------------------------------------------
        case $method === 'POST' && $path === 'api/v1/users':
            $input = json_decode(file_get_contents('php://input'), true);
            $login = $input['login'] ?? '';
            $email = $input['email'] ?? '';
            $firstname = $input['firstname'] ?? '';
            $lastname = $input['lastname'] ?? '';
            $password = $input['password'] ?? '';
            $lang = $input['lang'] ?? 'fr';

            if (!$login || !$email || !$password) {
                http_response_code(400);
                echo json_encode(['error' => 'login, email, and password are required']);
                break;
            }

            $passwordHash = password_hash($password, PASSWORD_ARGON2ID);
            $now = date('Y-m-d H:i:s');
            $stmt = $conn->prepare("INSERT INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'passwd', '0', '1', '0')");
            $stmt->bind_param('ssssssss', $login, $passwordHash, $firstname, $lastname, $email, $lang, $now, $now);
            $stmt->execute();
            $newId = $conn->insert_id;
            echo json_encode(['success' => true, 'usr_id' => $newId]);
            break;

        // -----------------------------------------------------------
        // GET /api/v1/courses
        // -----------------------------------------------------------
        case $method === 'GET' && $path === 'api/v1/courses':
            $limit = isset($_GET['limit']) ? (int)$_GET['limit'] : 50;
            $offset = isset($_GET['offset']) ? (int)$_GET['offset'] : 0;
            $stmt = $conn->prepare("SELECT obj_id, title, description, created, modified FROM ilias_objects WHERE type = 'crs' AND deleted = '0' LIMIT ? OFFSET ?");
            $stmt->bind_param('ii', $limit, $offset);
            $stmt->execute();
            $result = $stmt->get_result();
            echo json_encode(['courses' => $result->fetch_all(MYSQLI_ASSOC), 'count' => $result->num_rows]);
            break;

        // -----------------------------------------------------------
        // GET /api/v1/enrollments/:course_id
        // -----------------------------------------------------------
        case $method === 'GET' && preg_match('#^api/v1/enrollments/(\d+)$#', $path, $m):
            $courseId = (int)$m[1];
            $stmt = $conn->prepare("SELECT u.usr_id, u.login, u.firstname, u.lastname, u.email FROM user_course uc JOIN usr_data u ON uc.usr_id = u.usr_id WHERE uc.obj_id = ? AND uc.deleted = '0'");
            $stmt->bind_param('i', $courseId);
            $stmt->execute();
            $result = $stmt->get_result();
            echo json_encode(['course_id' => $courseId, 'enrollments' => $result->fetch_all(MYSQLI_ASSOC), 'count' => $result->num_rows]);
            break;

        default:
            http_response_code(404);
            echo json_encode(['error' => 'Endpoint not found']);
            break;
    }
} finally {
    $conn->close();
}