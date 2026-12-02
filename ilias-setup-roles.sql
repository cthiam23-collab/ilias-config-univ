-- ===========================================================================
-- ILIAS Post-Setup Script - ABS University Business School
-- Creates co-admin role, admin users, courses, categories
-- Run AFTER ILIAS installation:
--   docker exec ilias-mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs < ilias-setup-roles.sql
-- ===========================================================================

USE ilias_abs;

-- ===========================================================================
-- SECTION 1: Co-Administrator Role
-- ===========================================================================
-- ILIAS already creates default roles (Administrator, User, Guest, etc.)
-- We add a Co-Administrator with extended admin access

SET @coadmin_role_title = 'Co-Administrator';
SET @coadmin_role_desc = 'Co-administrateur de la plateforme eCampus - Gestion complète avec droits étendus';
SET @coadmin_role_created = NOW();

INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
SELECT @coadmin_role_title, @coadmin_role_desc, 'abs', @coadmin_role_created, @coadmin_role_created, '0', 0
FROM dual
WHERE NOT EXISTS (
    SELECT 1 FROM roles WHERE title = @coadmin_role_title AND client_id = 'abs'
);

SET @coadmin_role_id = (SELECT role_id FROM roles WHERE title = @coadmin_role_title AND client_id = 'abs' LIMIT 1);

-- Grant co-admin most admin permissions (mirror Administrator role permissions)
-- These are the standard admin permission object IDs in ILIAS
INSERT IGNORE INTO roles_permissions (role_id, obj_id, perm)
SELECT @coadmin_role_id, obj_id, perm FROM roles_permissions
WHERE role_id = (SELECT role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1)
  AND NOT EXISTS (
    SELECT 1 FROM roles_permissions WHERE role_id = @coadmin_role_id AND obj_id = roles_permissions.obj_id
  );

-- Remove client deletion permission from co-admin
DELETE FROM roles_permissions
WHERE role_id = @coadmin_role_id
  AND obj_id = (SELECT obj_id FROM ilias_objects WHERE title = 'Client Administration' LIMIT 1);

-- ===========================================================================
-- SECTION 2: Administrator User Accounts
-- ===========================================================================

-- Primary Root Administrator
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'root',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltRoot$rootHashPlaceholder',
    'Root',
    'Administrator',
    'root@ecampus.abs-univ.com',
    'fr',
    NOW(),
    NOW(),
    'passwd',
    '0',
    '1',
    '0'
);

SET @root_user_id = (SELECT usr_id FROM usr_data WHERE login = 'root' LIMIT 1);

-- Co-Administrator Account
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'coadmin',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltCoadmin$coadminHashPlaceholder',
    'Co-Admin',
    'ABS University',
    'coadmin@ecampus.abs-univ.com',
    'fr',
    NOW(),
    NOW(),
    'passwd',
    '0',
    '1',
    '0'
);

SET @coadmin_user_id = (SELECT usr_id FROM usr_data WHERE login = 'coadmin' LIMIT 1);

-- ===========================================================================
-- SECTION 3: Role Assignments
-- ===========================================================================

-- Root gets Administrator role (role_id = 1 is default in ILIAS)
INSERT IGNORE INTO usr_role (usr_id, role_id)
SELECT @root_user_id, role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1;

-- Co-admin gets Co-Administrator role
INSERT IGNORE INTO usr_role (usr_id, role_id)
SELECT @coadmin_user_id, @coadmin_role_id;

-- ===========================================================================
-- SECTION 4: Course Categories (Organization Structure)
-- ===========================================================================

-- Main eCampus Category
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES ('cat', 'ABS University eCampus', 'Catégorie principale de l\'eCampus - ABS University Business School', NOW(), NOW(), @root_user_id);

SET @main_cat_id = LAST_INSERT_ID();

-- Faculty sub-categories
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Faculté - Gestion des Affaires', 'Cours de gestion des affaires et administration', NOW(), NOW(), @root_user_id),
    ('cat', 'Faculté - Finance', 'Cours de finance et comptabilité', NOW(), NOW(), @root_user_id),
    ('cat', 'Faculté - Marketing', 'Cours de marketing et communication', NOW(), NOW(), @root_user_id),
    ('cat', 'Faculté - Ressources Humaines', 'Cours de gestion des ressources humaines', NOW(), NOW(), @root_user_id),
    ('cat', 'Faculté - Commerce International', 'Cours de commerce et relations internationales', NOW(), NOW(), @root_user_id),
    ('cat', 'Faculté - Droit des Affaires', 'Cours de droit commercial et des affaires', NOW(), NOW(), @root_user_id),
    ('cat', 'Faculté - Économie', 'Cours d\'économie et sciences sociales', NOW(), NOW(), @root_user_id);

SET @fac_cat_ids = LAST_INSERT_ID();

-- Training & Resources categories
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Formation Continue', 'Certifications et formations professionnelles continues', NOW(), NOW(), @root_user_id),
    ('cat', 'Ressources Étudiantes', 'Supports, guides et ressources pour les étudiants', NOW(), NOW(), @root_user_id),
    ('cat', 'Support Technique', 'Documentation technique et aide pour la plateforme', NOW(), NOW(), @root_user_id),
    ('cat', 'Ressources Pédagogiques', 'Outils et méthodologies pour les enseignants', NOW(), NOW(), @root_user_id);

-- ===========================================================================
-- SECTION 5: Default Courses (Template Structure)
-- ===========================================================================

INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('crs', 'Administration des Affaires - Module 1', 'Introduction aux fondamentaux de l\'administration des affaires', NOW(), NOW(), @root_user_id),
    ('crs', 'Finance - Analyse Financière', 'Bases de l\'analyse financière et de la comptabilité', NOW(), NOW(), @root_user_id),
    ('crs', 'Marketing Digital', 'Stratégies de marketing digital et réseaux sociaux', NOW(), NOW(), @root_user_id),
    ('crs', 'Initiation au Numérique', 'Outils numériques essentiels pour étudiants', NOW(), NOW(), @root_user_id);

-- ===========================================================================
-- SECTION 6: Groups
-- ===========================================================================

INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES
    ('Corps Enseignant ABS', 'Groupe officiel du corps enseignant', 'abs', NOW(), NOW(), '0', @root_user_id),
    ('Étudiants Absents Actifs', 'Groupe pour les étudiants inscrits et actifs', 'abs', NOW(), NOW(), '0', @root_user_id),
    ('Administration eCampus', 'Groupe admin de la plateforme eCampus', 'abs', NOW(), NOW(), '0', @root_user_id);

-- ===========================================================================
-- SECTION 7: Welcome News Item
-- ===========================================================================

INSERT IGNORE INTO news_items (title, body, created, modified, author_id, client_id, active)
VALUES (
    'Bienvenue sur l\'eCampus ABS University',
    'Nous sommes heureux de vous accueillir sur la plateforme eLearning de l\'ABS University Business School.

Cette plateforme vous permettra d\'accéder à vos cours, de passer des évaluations, de collaborer avec vos camarades et enseignants, et de suivre votre progression.

📚 Accès aux cours et ressources
📝 Évaluations et quiz
💬 Forums et messagerie
📅 Calendrier et rappels

Pour toute assistance, contactez-nous à support@ecampus.abs-univ.com',
    NOW(),
    NOW(),
    @root_user_id,
    'abs',
    '1'
);

-- ===========================================================================
-- SECTION 8: System Settings (if they don't exist)
-- ===========================================================================

INSERT IGNORE INTO settings (setting, value, client_id) VALUES
    ('default_course_type', 'course', 'abs'),
    ('default_course_view', 'session', 'abs'),
    ('default_enrollment_mode', 'direct', 'abs'),
    ('display_language', 'fr', 'abs'),
    ('default_timezone', 'Africa/Algiers', 'abs'),
    ('date_format', 'd.m.Y', 'abs'),
    ('time_format', 'H:i', 'abs'),
    ('grade_scale_max', '20', 'abs'),
    ('certificate_language', 'fr', 'abs'),
    ('enable_self_registration', '1', 'abs'),
    ('require_email_verification', '1', 'abs'),
    ('show_password_reset', '1', 'abs'),
    ('session_timeout', '3600', 'abs'),
    ('max_upload_size', '256', 'abs')
ON DUPLICATE KEY UPDATE value = VALUES(value);
