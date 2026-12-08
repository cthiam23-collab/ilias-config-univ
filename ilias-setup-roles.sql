-- ===========================================================================
-- DO NOT RUN THIS FILE ON THE eCampus INSTALLATION.
-- ---------------------------------------------------------------------------
-- Kept for reference only. It was written against an assumed schema and does
-- not match ILIAS 11:
--   * ILIAS stores the password hash in `usr_data.passwd` and the
--     authentication method in `usr_data.auth_mode`; this file writes
--     `password` and `auth_method`, which are not columns.
--   * The hash values are placeholders (`...HashPlaceholder`), not valid
--     argon2id, so every account it creates could not log in.
--   * It creates demo accounts (student, helpdesk, alumni, ...) that
--     ECAMPUS-ADMIN-CONFIG.md section 2 does not list.
--   * The root, cron and co-administrator accounts are created by ILIAS setup
--     and by apply-ecampus-coadmin.sh --accounts, never by raw SQL.
-- The roles, categories and courses below may still be useful as a starting
-- point for a scratch instance; adapt the columns first.
-- ===========================================================================
-- ===========================================================================
-- ILIAS Post-Setup Script - ABS University Business School
-- Comprehensive role hierarchy, accounts, organization, courses, and tools
-- Based on deep crawl of abs-univ.com — all 5 Licence + 16 Master programs
-- Inspired by Georg-August-Universität Göttingen eCampus sitemap
--
-- Run AFTER ILIAS installation:
--   docker exec ilias-mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs < ilias-setup-roles.sql
-- ===========================================================================

USE ilias_abs;

-- ===========================================================================
-- SECTION 1: ROLE HIERARCHY
-- ===========================================================================

-- 1a. Co-Administrator
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Co-Administrator',
    'Co-administrateur de la plateforme eCampus - Gestion complète avec droits étendus',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_coadmin = (SELECT role_id FROM roles WHERE title = 'Co-Administrator' AND client_id = 'abs' LIMIT 1);

INSERT IGNORE INTO roles_permissions (role_id, obj_id, perm)
SELECT @role_coadmin, obj_id, perm FROM roles_permissions
WHERE role_id = (SELECT role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1)
  AND NOT EXISTS (
      SELECT 1 FROM roles_permissions WHERE role_id = @role_coadmin AND obj_id = roles_permissions.obj_id
  );
DELETE FROM roles_permissions
WHERE role_id = @role_coadmin AND obj_id = (SELECT obj_id FROM ilias_objects WHERE title = 'Client Administration' LIMIT 1);

-- 1b. Course Administrator
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Course Administrator', 'Administrateur de cours - Gestion des cours, participants et contenus d\'un département', 'abs', NOW(), NOW(), '0', 0);
SET @role_course_admin = (SELECT role_id FROM roles WHERE title = 'Course Administrator' AND client_id = 'abs' LIMIT 1);

-- 1c. Teacher / Instructor
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Teacher', 'Enseignant / Professeur - Création de contenu, évaluation, gestion des participants', 'abs', NOW(), NOW(), '0', 0);
SET @role_teacher = (SELECT role_id FROM roles WHERE title = 'Teacher' AND client_id = 'abs' LIMIT 1);

-- 1d. Teaching Assistant
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Teaching Assistant', 'Assistant pédagogique - Évaluation, modération forums, support aux étudiants', 'abs', NOW(), NOW(), '0', 0);
SET @role_ta = (SELECT role_id FROM roles WHERE title = 'Teaching Assistant' AND client_id = 'abs' LIMIT 1);

-- 1e. Class Representative
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Class Representative', 'Délégué(e) de classe - Interface entre étudiants et enseignant', 'abs', NOW(), NOW(), '0', 0);
SET @role_classrep = (SELECT role_id FROM roles WHERE title = 'Class Representative' AND client_id = 'abs' LIMIT 1);

-- 1f. Site Administrator
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Site Administrator', 'Administrateur de site - Gestion des catégories et sites secondaires', 'abs', NOW(), NOW(), '0', 0);
SET @role_siteadmin = (SELECT role_id FROM roles WHERE title = 'Site Administrator' AND client_id = 'abs' LIMIT 1);

-- 1g. Alumni
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Alumni', 'Ancien(ne) étudiant(e) - Accès permanent aux ressources et à la communauté', 'abs', NOW(), NOW(), '0', 0);
SET @role_alumni = (SELECT role_id FROM roles WHERE title = 'Alumni' AND client_id = 'abs' LIMIT 1);

-- 1h. Helpdesk / Support
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Helpdesk', 'Support technique eCampus - Gestion des tickets, assistance utilisateurs', 'abs', NOW(), NOW(), '0', 0);
SET @role_helpdesk = (SELECT role_id FROM roles WHERE title = 'Helpdesk' AND client_id = 'abs' LIMIT 1);

-- 1i. E-Assistant (inspired by uni-goettingen)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('E-Assistant', 'Assistant numérique - Support aux cours en ligne, modération outils numériques', 'abs', NOW(), NOW(), '0', 0);
SET @role_eassistant = (SELECT role_id FROM roles WHERE title = 'E-Assistant' AND client_id = 'abs' LIMIT 1);

-- 1j. Researcher
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES ('Researcher', 'Chercheur(euse) - Projets de recherche, laboratoires, publications', 'abs', NOW(), NOW(), '0', 0);
SET @role_researcher = (SELECT role_id FROM roles WHERE title = 'Researcher' AND client_id = 'abs' LIMIT 1);

-- ===========================================================================
-- SECTION 2: ADMIN & DEMO USER ACCOUNTS
-- ===========================================================================

INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES
    -- Primary Root Administrator
    ('root', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltRoot$rootHashPlaceholder', 'Root', 'Administrator', 'root@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Co-Administrator
    ('coadmin', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltCoadmin$coadminHashPlaceholder', 'Co-Admin', 'ABS University', 'coadmin@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- ILIAS Default Super-Admin
    ('iliasadmin', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltIlias$IliasHashPlaceholder', 'ILIAS', 'Super Admin', 'iliasadmin@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Demo Professor / Instructor
    ('professor', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltProf$ProfHashPlaceholder', 'Demo', 'Professor', 'professor@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Demo Teaching Assistant
    ('ta_demo', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltTa$TaHashPlaceholder', 'Demo', 'Teaching Assistant', 'ta@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Demo Student
    ('student', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltStu$StuHashPlaceholder', 'Demo', 'Student', 'student@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Helpdesk
    ('helpdesk', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltHelp$HelpHashPlaceholder', 'Help', 'Desk', 'helpdesk@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Alumni
    ('alumni', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltAlum$AlumHashPlaceholder', 'Alumni', 'Representative', 'alumni@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- E-Assistant
    ('eassistant', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltEA$EAHashPlaceholder', 'E-Assistant', 'Digital Support', 'eassistant@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    -- Class Representative
    ('classrep', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltCR$CRHashPlaceholder', 'Class', 'Representative', 'classrep@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0');

SET @uid_root       = (SELECT usr_id FROM usr_data WHERE login = 'root' LIMIT 1);
SET @uid_coadmin    = (SELECT usr_id FROM usr_data WHERE login = 'coadmin' LIMIT 1);
SET @uid_iliasadmin = (SELECT usr_id FROM usr_data WHERE login = 'iliasadmin' LIMIT 1);
SET @uid_professor  = (SELECT usr_id FROM usr_data WHERE login = 'professor' LIMIT 1);
SET @uid_ta         = (SELECT usr_id FROM usr_data WHERE login = 'ta_demo' LIMIT 1);
SET @uid_student    = (SELECT usr_id FROM usr_data WHERE login = 'student' LIMIT 1);
SET @uid_helpdesk   = (SELECT usr_id FROM usr_data WHERE login = 'helpdesk' LIMIT 1);
SET @uid_alumni     = (SELECT usr_id FROM usr_data WHERE login = 'alumni' LIMIT 1);
SET @uid_eassistant = (SELECT usr_id FROM usr_data WHERE login = 'eassistant' LIMIT 1);
SET @uid_classrep   = (SELECT usr_id FROM usr_data WHERE login = 'classrep' LIMIT 1);

-- Department Heads (one per faculty — replace with real names)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES
    ('dept_ba',       '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head BA',        'ba-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_ir',       '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head IR',        'ir-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_journ',    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Journalism',  'journ-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_cs',       '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Computer Sci','cs-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_geo',      '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Geological',  'geo-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_mba',      '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head MBA',        'mba-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_finance',  '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Finance',     'fin-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_dur',      '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Development', 'dev-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_defense',  '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Defense',     'def-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_entre',    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Entrepreneurship', 'entre-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0');

SET @uid_dept_ba      = (SELECT usr_id FROM usr_data WHERE login = 'dept_ba'      LIMIT 1);
SET @uid_dept_ir      = (SELECT usr_id FROM usr_data WHERE login = 'dept_ir'      LIMIT 1);
SET @uid_dept_journ   = (SELECT usr_id FROM usr_data WHERE login = 'dept_journ'   LIMIT 1);
SET @uid_dept_cs      = (SELECT usr_id FROM usr_data WHERE login = 'dept_cs'      LIMIT 1);
SET @uid_dept_geo     = (SELECT usr_id FROM usr_data WHERE login = 'dept_geo'     LIMIT 1);
SET @uid_dept_mba     = (SELECT usr_id FROM usr_data WHERE login = 'dept_mba'     LIMIT 1);
SET @uid_dept_fin     = (SELECT usr_id FROM usr_data WHERE login = 'dept_finance' LIMIT 1);
SET @uid_dept_dur     = (SELECT usr_id FROM usr_data WHERE login = 'dept_dur'     LIMIT 1);
SET @uid_dept_defense = (SELECT usr_id FROM usr_data WHERE login = 'dept_defense' LIMIT 1);
SET @uid_dept_entre   = (SELECT usr_id FROM usr_data WHERE login = 'dept_entre'   LIMIT 1);

-- Researcher demo accounts (for research groups and labs)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES
    ('researcher1', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltR1$R1HashPlaceholder', 'Aminata', 'Traoré', 'aminata.traore@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('researcher2', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltR2$R2HashPlaceholder', 'Kwame', 'Asante', 'kwame.asante@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('researcher3', '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltR3$R3HashPlaceholder', 'Fatou', 'Diallo', 'fatou.diallo@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0');

SET @uid_researcher1 = (SELECT usr_id FROM usr_data WHERE login = 'researcher1' LIMIT 1);
SET @uid_researcher2 = (SELECT usr_id FROM usr_data WHERE login = 'researcher2' LIMIT 1);
SET @uid_researcher3 = (SELECT usr_id FROM usr_data WHERE login = 'researcher3' LIMIT 1);

-- ===========================================================================
-- SECTION 3: ROLE ASSIGNMENTS
-- ===========================================================================

-- Platform admins
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_root, role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_coadmin, @role_coadmin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_iliasadmin, role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1;

-- Demo accounts
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_professor, @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_ta, @role_ta;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_student, (SELECT role_id FROM roles WHERE title = 'User' AND client_id = 'abs' LIMIT 1);
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_helpdesk, @role_helpdesk;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_alumni, @role_alumni;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_eassistant, @role_eassistant;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_classrep, @role_classrep;

-- Department heads get Course Administrator + Teacher roles
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ba,       @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ba,       @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ir,       @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ir,       @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_journ,    @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_journ,    @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_cs,       @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_cs,       @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_geo,      @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_geo,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_mba,      @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_mba,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_fin,      @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_fin,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_dur,      @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_dur,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_defense,  @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_defense,  @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_entre,    @role_course_admin; INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_entre,    @role_teacher;

-- Researchers
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_researcher1, @role_researcher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_researcher2, @role_researcher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_researcher3, @role_researcher;

-- ===========================================================================
-- SECTION 4: ORGANIZATIONAL CATEGORIES
-- Based on crawled abs-univ.com structure + uni-goettingen.de eCampus sitemap
-- ===========================================================================

-- 4a. Main eCampus Category
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES ('cat', 'ABS University eCampus', 'Plateforme eLearning de l\'ABS University — Bamako (Hamdallaye ACI 2000) et Accra, Ghana', NOW(), NOW(), @uid_root);
SET @main_cat = LAST_INSERT_ID();

-- 4b. LICENCE PROGRAMS (5 Bachelor programs — 3 years, 180 ECTS)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Licence — Administration des Affaires',
     'Licence 3 ans / 6 semestres / 180 ECTS — 1 025 000 FCFA/an.
     Développement de compétences en gestion, finance, marketing, RH et entrepreneuriat.
     Blocks: Théorie management, Économie, Comptabilité, Finance d\'entreprise, Droit des affaires, Marketing, RH, Chaîne logistique, Entrepreneuriat, Outils digitaux.
     Parcours L3: Marketing; Audit & Contrôle; Banque & Finance; RH; Agrobusiness.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Licence — Relations et Affaires Internationales',
     'Licence 3 ans / 6 semestres / 180 ECTS — 1 250 000 FCFA/an.
     Formation d\'analysts de questions internationales, préparation de dossiers diplomatiques.
     Blocks: Géopolitique, Droit international, Économie internationale, Politique publique, Communication interculturelle, Langues (FR/EN/ES progressif).
     Carrières: Diplomatie, organisations internationales, coopération, ONG, commerce.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Licence — Journalisme et Communication',
     'Licence 3 ans / 6 semestres / 180 ECTS — 1 250 000 FCFA/an.
     Production de contenu fiable, clair et adapté aux médias modernes.
     Blocks: Recherche et vérification de l\'information, Écriture et production, Production audiovisuelle, Web journalisme, Communication institutionnelle, Éthique des médias.
     Carrières: Journalisme, médias, communication d\'entreprise, relations publiques.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Licence — Ingénierie Informatique',
     'Licence 3 ans / 6 semestres / 180 ECTS — 1 025 000 FCFA/an.
     Conception et implémentation de solutions informatiques fiables et sécurisées.
     Blocks: Fondamentaux scientifiques (mathématiques, logique, algorithmes), Programmation, Systèmes et réseaux, Gestion des données, Développement web et mobile, Cybersécurité.
     Carrières: Génie logiciel, développement web, data science, cybersécurité, infrastructure IT.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Licence — Génie Géologique, Civil et Minier',
     'Licence 3 ans / 6 semestres / 180 ECTS — 1 025 000 FCFA/an.
     Formation en ingénierie géologique, génie civil et génie minier.
     Cœur commun: Management, économie, comptabilité, finance, marketing, droit, RH, gestion de projet.
     Carrières: Ingénierie géologique, génie civil, ingénierie minière.',
     NOW(), NOW(), @uid_root);

-- 4c. MASTER PROGRAMS (16 Master programs — 2 ans, 120 ECTS, 1 500 000 FCFA/an)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'MBA — Administration des Affaires',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Accès: Diplôme de licence ou équivalent. Défense Master: 150 000 FCFA.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Management de Projets',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Méthodologies de gestion de projets, planification, suivi-évaluation, gestion des risques.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Management International Business',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Stratégies business internationales, commerce transfrontalier, gestion multiculturelle.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Finance d\'Entreprise et Ingénierie Financière',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Analyse financière, valorisation, produits dérivés, ingénierie financière.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Finance Islamique',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Instruments financiers islamiques (Sukuk, Murabaha, Mudaraba), conformité Shariah, banques islamiques.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Audit et Contrôle de Gestion',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Audit interne/externe, contrôle de gestion, risques, gouvernance d\'entreprise.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Supply Chain Management',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Optimisation de la chaîne d\'approvisionnement, logistique, gestion des stocks, procurement.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Développement Durable et RSE',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Stratégie RSE, normes environnementales, développement durable en Afrique, reporting ESG.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Gouvernance et Marchés Publics',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Marchés publics africains, réglementation, négociation, contrats publics.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Management des Ressources Humaines',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Gestion stratégique des RH, développement organisationnel, gestion des talents.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Ingénierie Informatique',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Intelligence artificielle, big data, cybersécurité avancée, architecture cloud.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Génie Minier',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Exploration minière, métallurgie, gestion environnementale des mines, exploitation.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Journalisme',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Journalisme d\'investigation, data journalism, multimédia, médias africains.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Relations et Affaires Internationales',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Diplomatie avancée, négociation internationale, sécurité mondiale, intégration africaine.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Entrepreneuriat',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Innovation, lean startup, financement d\'entreprises, entrepreneuriat social en Afrique.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Master — Stratégie et Politique de Défense',
     'Master M1/M2 — 2 ans / 4 semestres / 120 ECTS — 1 500 000 FCFA/an.
     Stratégie militaire, politique de défense africaine, opérations de paix, sécurité maritime.',
     NOW(), NOW(), @uid_root);

-- 4d. ENGLISH ACADEMY
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'English Academy',
     'Programmes d\'anglais pour étudiants ABS et professionnels.
     Méthodologie: 80% pratique, 20% théorie.
     Tests de placement et suivi individualisé.
     Ateliers, simulations (entretiens, réunions), échanges linguistiques, événements culturels.',
     NOW(), NOW(), @uid_root),
    ('cat', 'English Academy — Anglais pour Étudiants',
     'Renforcement des bases en anglais académique: présentations orales, compréhension de documents, rédaction académique. Compatible avec les emplois du temps universitaires.',
     NOW(), NOW(), @uid_root),
    ('cat', 'English Academy — Anglais pour Professionnels',
     'Anglais des affaires: réunions, emails, négociation, présentations professionnelles, communications internationales.',
     NOW(), NOW(), @uid_root);

-- 4e. ADMISSIONS
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Admissions',
     'Processus d\'admission en 6 étapes pour tous les programmes.
     Frais: Candidature 15 000 FCFA (tous programmes).
     Licence: Bac ou équivalent. Master M1: Licence ou équivalent. Master M2: M1 ou équivalent.
     Admission soumise à l\'approbation de la Direction des Études.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Admissions — Conditions par Programme',
     'Exigences L1/L2/L3/M1/M2: documents requis, seuils de sélection, VAE (Validation des Acquis de l\'Expérience).',
     NOW(), NOW(), @uid_root),
    ('cat', 'Admissions — Étudiants Internationaux',
     'Procédures spéciales: visas, hébergement, test de niveau, soutien linguistique.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Admissions — Aide Financière et Bourses',
     'Bourses de méritat, aides régionales, financement étudiant.',
     NOW(), NOW(), @uid_root);

-- 4f. ACADEMIC RESOURCES
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Ressources Académiques',
     'Catalogue des cours, approche pédagogique, départements, calendrier académique.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Ressources — Catalogue des Cours',
     'Catalogue complet des cours par programme et par semestre. Blocks disciplinaires détaillés.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Ressources — Approche Pédagogique',
     'Ratio 80/20 pratique/théorie sur tous les programmes. Méthodologies d\'enseignement, évaluations.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Ressources — Départements',
     'Structures départementales, chefs de département, délégués e-Learning.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Ressources — Calendrier Académique',
     'Semestres, deadlines, périodes d\'examen, vacances académiques.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Ressources — Innovation et Entrepreneuriat',
     'Incubateur, bourses d\'innovation, projets étudiants, concours startup.',
     NOW(), NOW(), @uid_root);

-- 4g. STUDENT LIFE (based on abs-univ.com student resources)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Vie Étudiante',
     'Vie sur le campus, associations, sport, culture, événements sociaux.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Vie — Vie sur le Campus',
     'Bamako (Hamdallaye ACI 2000) et Accra, Ghana. Installations, services, transportation.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Vie — Restauration',
     'Cafétéria, options de repas, régimes spéciaux.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Vie — Logement',
     'Résidences universitaires, logement à proximité, hébergement Accra/Bamako.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Vie — Sports et Loisirs',
     'Activités sportives, clubs, compétitions inter-universitaires.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Vie — Associations Étudiantes',
     'Clubs, organisations, associations culturelles et sociales.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Vie — Service International',
     'Services pour étudiants internationaux: orientation, intégration culturelle, soutien.',
     NOW(), NOW(), @uid_root);

-- 4h. RESEARCH & PUBLICATIONS
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Recherche et Publications',
     'Centres de recherche, publications, groupes de travail, conférences.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Recherche — Centres de Recherche',
     'Centres de recherche ABS: finance islamique, développement durable, gouvernance africaine.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Recherche — Publications',
     'Revue de recherche, papers, thèses, working papers ABS.',
     NOW(), NOW(), @uid_root);

-- 4i. DIGITAL LEARNING TOOLS (uni-goettingen eCampus sitemap inspiration)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Outils Numériques eCampus',
     'Vue d\'ensemble des outils numériques H5P, SCORM, E-Assistant.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Enregistrements de Cours',
     'Cours magistraux enregistrés, vidéos, screencasts, podcast.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — E-Portfolios',
     'Portfolios numériques étudiants et enseignants.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Modules Interactifs',
     'Vidéos interactives, cartes d\'apprentissage, jeux en salle de classe.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Salles de Cours Numériques',
     'Séances en direct, vidéoconférences, tableaux blancs interactifs.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Médiathèque',
     'Serveur média, illustrations, podcasts audio.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Intelligence Artificielle',
     'Chatbot IA académique, outils IA pour l\'apprentissage.',
     NOW(), NOW(), @uid_root);

-- 4j. EXAMINATION HUB
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Centre d\'Évaluations',
     'Portail central des examens et évaluations.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Évaluations — Banque de Questions',
     'Questionnaires par matière, examens précédents.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Évaluations — Examens en Ligne',
     'Salles d\'examen, modalités, calendrier e-examinations.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Évaluations — Grading et Résultats',
     'Rubriques de notation, bulletins, statistiques.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Évaluations — Devoirs et Exercices',
     'Soumissions, deadlines, feedback, exercices notés.',
     NOW(), NOW(), @uid_root);

-- 4k. SERVICES & SUPPORT
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Services Étudiants',
     'Orientation, inscriptions, guides, formulaires.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Services — Carrière et Stage',
     'Offres de stage, emplois, ateliers CV, préparation entretiens, entreprises partenaires, job board global.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Services — Bibliothèque Numérique',
     'Thèses, manuels, livres numériques, base de données académiques.',
     NOW(), NOW(), @uid_root),
    ('cat', 'Services — Support Technique',
     'Documentation, tutoriels, FAQ, base de connaissances.',
     NOW(), NOW(), @uid_root);

-- 4l. PLATFORM CONCEPT
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Concept e-Learning',
     'Politique e-Learning, cadre pédagogique, standards.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — IT Services',
     'Services informatiques, accès, numéros utiles.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Équipe',
     'Contact, équipe projet, comité de pilotage.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — FAQ',
     'Questions fréquentes, guides utilisateurs.',
     NOW(), NOW(), @uid_root),
    ('cat', 'eCampus — Protection des Données',
     'Politique de confidentialité, mentions légales, cookies (RGPD).',
     NOW(), NOW(), @uid_root);

-- ===========================================================================
-- SECTION 5: DEMO COURSES (expanded with crawled program data)
-- All Licence + Master courses organized by program
-- ===========================================================================

INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    -- ===== LICENCE — ADMINISTRATION DES AFFAIRES =====
    ('crs', 'L1 — Fondamentaux du Management', 'Théorie du management et de l\'organisation: évolution de la pensée managériale, structures organisationnelles, prise de décision.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Économie Générale', 'Microéconomie et macroéconomie: offre et demande, PIB, inflation, politique monétaire.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Comptabilité Générale', 'Plan comptable, écritures comptables, bilan, compte de résultat.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Mathématiques Financières', 'Intérêts, annuités, amortissements, valeur temps de l\'argent.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Droit des Affaires', 'Contrats, sociétés, commerce, propriété intellectuelle.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Marketing Fondamental', 'Besoins du consommateur, segmentation, mix marketing 4P.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Communication d\'Entreprise', 'Communication interne et externe, outils, crise.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Anglais des Affaires', 'Vocabulaire business, emails professionnels, présentations.', NOW(), NOW(), @uid_root),

    ('crs', 'L2 — Analyse Financière', 'États financiers, ratios financiers, analyse de bilan.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Finance d\'Entreprise', 'Investissement, financement, gestion de trésorerie, budget.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Management des Ressources Humaines', 'Recrutement, formation, évaluation, développement des compétences.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Chaîne Logistique', 'Approvisionnement, production, distribution, gestion des stocks.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Marketing Digital', 'SEO/SEM, réseaux sociaux, analytics, growth hacking.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Gestion de Projet', 'Méthodologies Agile, Waterfall, planification, suivi.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Entrepreneuriat', 'Business model canvas, lean startup, pitch deck.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Outils Digitaux pour la Gestion', 'Excel avancé, ERP, outils de collaboration, analyse de données.', NOW(), NOW(), @uid_root),

    ('crs', 'L3 — Marketing Avancé', 'Stratégie de marque, branding, marketing digital avancé, e-commerce.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Audit et Contrôle de Gestion', 'Audit interne, contrôles de gestion, indicateurs de performance.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Ingénierie Bancaire et Financière', 'Produits bancaires, marchés financiers, gestion de portefeuille.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Gestion Avancée des RH', 'GPEC, management par compétences, climat social.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Agrobusiness', 'Chaîne de valeur agricole, transformation, commercialisation.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Projet de Fin d\'Études', 'Recherche appliquée, rédaction, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== LICENCE — RELATIONS INTERNATIONALES =====
    ('crs', 'L1 — Géopolitique Mondiale', 'Acteurs internationaux, conflits, ressources, globalisation.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Droit International Public', 'ONU, CIJ, traités, droit humanitaire.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Économie Internationale', 'Commerce international, OMC, FMI, Banque mondiale.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Civilisation et Histoire', 'Civilisations africaines, histoire contemporaine, indépendances.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Anglais Avancé', 'Grammaire avancée, rédaction académique, débat.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Espagnol Introductif', 'Alphabet, prononciation, salutations, présent.', NOW(), NOW(), @uid_root),

    ('crs', 'L2 — Diplomatie et Protocole', 'Négociation diplomatique, protocole, conférences internationales.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Organisation des Nations Unies', 'Système ONU, agences spécialisées, conseils.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Intégration Africaine', 'Union africaine, CEDEAO, UEMOA, zones de libre-échange.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Coopération et Développement', 'Aide au développement, ONG, projets de coopération.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Traduction et Interprétariat', 'Méthodologie de traduction, interprétation consécutive.', NOW(), NOW(), @uid_root),

    ('crs', 'L3 — Diplomatie Economique', 'Diplomatie commerciale, lobbyisme, relations économiques extérieures.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Sécurité Internationale', 'Sécurité globale, terrorisme, cyber-sécurité, paix.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Projet de Fin d\'Études', 'Recherche appliquée, rédaction, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== LICENCE — JOURNALISME ET COMMUNICATION =====
    ('crs', 'L1 — Recherche et Vérification de l\'Information', 'Sources, fact-checking, enquêtes, interviews.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Rédaction et Production', 'Articles, chroniques, dossiers, style journalistique.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Production Audiovisuelle', 'Caméra, montage, son, radiodiffusion.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Web Journalisme', 'CMS, réseaux sociaux, podcasts vidéo, newsletter.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Éthique des Médias', 'Déontologie, liberté de presse, droit de la communication.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Histoire de la Presse', 'Évolution de la presse, médias africains, presse en ligne.', NOW(), NOW(), @uid_root),

    ('crs', 'L2 — Journalisme d\'Investigation', 'Enquêtes de terrain, sources, filtrage, publication.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Communication d\'Entreprise', 'Relations publiques, communication de crise, corporate.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Communication Digitale', 'Social media management, content marketing, branding digital.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Data Journalisme', 'Visualisation de données, outils numériques, journalisme de données.', NOW(), NOW(), @uid_root),

    ('crs', 'L3 — Projet de Fin d\'Études', 'Portfolio journalistique, rédaction, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== LICENCE — INGÉNIERIE INFORMATIQUE =====
    ('crs', 'L1 — Mathématiques et Logique', 'Algèbre, analyse, logique propositionnelle, ensembles.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Algorithmes et Programmation', 'Structures de données, tri, recherche, complexité.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Architecture des Ordinateurs', 'CPU, mémoire, bus, périphériques.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Initiation au Développement Web', 'HTML, CSS, JavaScript basique.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Bases de Données', 'Modèle relationnel, SQL, normalisation.', NOW(), NOW(), @uid_root),

    ('crs', 'L2 — Programmation Avancée', 'POO, design patterns, génie logiciel.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Systèmes et Réseaux', 'Linux, TCP/IP, routage, sécurité réseau.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Développement Mobile', 'Android/iOS, React Native, Flutter.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Bases de Données Avancées', 'NoSQL, indexation, requêtes optimisées.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Cybersécurité Fondamentale', 'Cryptographie, firewall, IDS/IPS, pentesting.', NOW(), NOW(), @uid_root),

    ('crs', 'L3 — Intelligence Artificielle', 'Machine learning, deep learning, NLP.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Cloud Computing', 'AWS, Azure, déploiement conteneurisé Docker.', NOW(), NOW(), @uid_root),
    ('crs', 'L3 — Projet de Fin d\'Études', 'Développement complet, documentation, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== LICENCE — GÉNIE GÉOLOGIQUE, CIVIL ET MINIER =====
    ('crs', 'L1 — Géologie Fondamentale', 'Minéraux, roches, tectonique des plaques, paléontologie.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Mécanique des Sols', 'Propriétés des sols, classification, essais de laboratoire.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Topographie', 'Levé de terrain, GPS, nivellement, plans.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Mathématiques pour l\'Ingénieur', 'Analyse, algèbre linéaire, équations différentielles.', NOW(), NOW(), @uid_root),
    ('crs', 'L1 — Résistance des Matériaux', 'Contraintes, déformations, flexion, torsion.', NOW(), NOW(), @uid_root),

    ('crs', 'L2 — Géologie de l\'Ingénieur', 'Géotechnique, fondations, tunnels, ouvrages souterrains.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Construction et BTP', 'Béton armé, charpente, matériaux de construction.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Exploitation Minière', 'Méthodes d\'extraction, concassage, broyage, traitement.', NOW(), NOW(), @uid_root),
    ('crs', 'L2 — Hydrologie', 'Cycle de l\'eau, nappes, rivières, crues.', NOW(), NOW(), @uid_root),

    ('crs', 'L3 — Projet de Fin d\'Études', 'Étude de cas complète, rapport, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== MBA =====
    ('crs', 'MBA — Stratégie d\'Entreprise', 'Analyse concurrentielle, avantages compétitifs, croissance.', NOW(), NOW(), @uid_root),
    ('crs', 'MBA — Leadership Avancé', 'Leadership transformationnel, intelligence émotionnelle, gestion du changement.', NOW(), NOW(), @uid_root),
    ('crs', 'MBA — Finance Avancée', 'Valorisation d\'entreprise, M&A, instruments dérivés.', NOW(), NOW(), @uid_root),
    ('crs', 'MBA — Management Interculturel', 'Management multiculturel, négociation internationale.', NOW(), NOW(), @uid_root),
    ('crs', 'MBA — Innovation et Transformation Digitale', 'Business models digitaux, disruption, agile.', NOW(), NOW(), @uid_root),
    ('crs', 'MBA — Séminaire de Synthèse', 'Projet conseil, présentation au comité de direction.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — FINANCE ISLAMIQUE =====
    ('crs', 'FI — Fondamentaux de la Finance Islamique', 'Sources, principes Shariah, interdits (Riba, Gharar, Maysir).', NOW(), NOW(), @uid_root),
    ('crs', 'FI — Instruments Financiers Islamiques', 'Sukuk, Murabaha, Mudaraba, Musharaka, Ijara.', NOW(), NOW(), @uid_root),
    ('crs', 'FI — Banques Islamiques', 'Modèle opérationnel, gestion des risques, conformité Shariah.', NOW(), NOW(), @uid_root),
    ('crs', 'FI — Tissage Sukuk', 'Structuration, notation, marché secondary.', NOW(), NOW(), @uid_root),
    ('crs', 'FI — Assurance Islamique (Takaful)', 'Modèle coopératif, fonds, gouvernance.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — STRATÉGIE ET POLITIQUE DE DÉFENSE =====
    ('crs', 'DP — Stratégie Militaire', 'Théorie de la guerre, Clausewitz, Sun Tzu, asymmetric warfare.', NOW(), NOW(), @uid_root),
    ('crs', 'DP — Politique de Défense Africaine', 'Architecture sécurité africaine, ECOWAS, AU.', NOW(), NOW(), @uid_root),
    ('crs', 'DP — Opérations de Paix', 'Mandats ONU, règles d\'engagement, post-conflit.', NOW(), NOW(), @uid_root),
    ('crs', 'DP — Sécurité Maritime', 'Golfe de Guinée, piraterie, ZEE, trafic.', NOW(), NOW(), @uid_root),
    ('crs', 'DP — Géopolitique des Ressources', 'Pétrole, gaz, minerais, eau en Afrique.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — ENTREPRENEURIAT =====
    ('crs', 'E — Innovation en Afrique', 'Modèles africains, frugal innovation, leapfrog.', NOW(), NOW(), @uid_root),
    ('crs', 'E — Financement d\'Entreprises', 'Venture capital, angel investing, crowdfunding, microfinance.', NOW(), NOW(), @uid_root),
    ('crs', 'E — Entrepreneurship Social', 'Impact measurement, B-Corp, ONG entrepreneuriales.', NOW(), NOW(), @uid_root),
    ('crs', 'E — Scale-up et Croissance', 'Mise à l\'échelle, internationalisation, opérations.', NOW(), NOW(), @uid_root),

    -- ===== SUPPLY CHAIN MANAGEMENT =====
    ('crs', 'SCM — Planification de la Chaîne', 'Demand forecasting, S&OP, planification agrégée.', NOW(), NOW(), @uid_root),
    ('crs', 'SCM — Logistique Internationale', 'Incoterms 2020, douanes, fret, multimodal.', NOW(), NOW(), @uid_root),
    ('crs', 'SCM — Procurement et Achats', 'Sourcing, négociation, contrats, suppliers.', NOW(), NOW(), @uid_root),
    ('crs', 'SCM — Gestion des Risques Supply Chain', 'Risques opérationnels, résilience, continuité.', NOW(), NOW(), @uid_root),

    -- ===== DÉVELOPPEMENT DURABLE ET RSE =====
    ('crs', 'DD — Stratégie RSE', 'Cadres ODD, reporting ESG, triple bottom line.', NOW(), NOW(), @uid_root),
    ('crs', 'DD — Management Environnemental', 'ISO 14001, analyse cycle de vie, empreinte carbone.', NOW(), NOW(), @uid_root),
    ('crs', 'DD — Finance Verte', 'Obligations vertes, ESG investing, carbon credits.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — MANAGEMENT DE PROJETS =====
    ('crs', 'MP — Méthodologies de Gestion de Projets', 'PMI/PMBOK, PRINCE2, Agile/Scrum, gestion de portfolio.', NOW(), NOW(), @uid_root),
    ('crs', 'MP — Planification et Suivi', 'Gantt, PERT, KPI, reporting, outils de planification.', NOW(), NOW(), @uid_root),
    ('crs', 'MP — Gestion des Risques Projet', 'Identification, analyse, réponse, monitoring des risques.', NOW(), NOW(), @uid_root),
    ('crs', 'MP — Gestion de Projet en Afrique', 'Contexte africain, projets d\'infrastructure, coopération.', NOW(), NOW(), @uid_root),
    ('crs', 'MP — Séminaire de Synthèse Projet', 'Projet pratique, présentation, évaluation.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — MANAGEMENT INTERNATIONAL BUSINESS =====
    ('crs', 'MIB — Stratégies Business Internationales', 'Entrée sur marchés internationaux, mode d\'entrée, globalisation.', NOW(), NOW(), @uid_root),
    ('crs', 'MIB — Commerce Transfrontalier Africain', 'ZLECAf, CEDEAO, UEMOA, barrières non tarifaires.', NOW(), NOW(), @uid_root),
    ('crs', 'MIB — Management Multiculturel', 'Leadership interculturel, gestion d\'équipes globales.', NOW(), NOW(), @uid_root),
    ('crs', 'MIB — Marketing International', 'Marketing cross-cultural, adaptation produit, branding global.', NOW(), NOW(), @uid_root),
    ('crs', 'MIB — Négociation Internationale', 'Techniques, protocoles, négociation multilatérale.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — FINANCE D\'ENTREPRISE ET INGÉNIERIE FINANCIÈRE =====
    ('crs', 'FEI — Analyse Financière Avancée', 'Consolidation, ratios avancés, analyse de flux.', NOW(), NOW(), @uid_root),
    ('crs', 'FEI — Valorisation d\'Entreprise', 'DCF, comparables, M&A, LBO.', NOW(), NOW(), @uid_root),
    ('crs', 'FEI — Produits Dérivés', 'Options, futures, swaps, couverture.', NOW(), NOW(), @uid_root),
    ('crs', 'FEI — Ingénierie Financière', 'Structuration, titrisation, Securitisation.', NOW(), NOW(), @uid_root),
    ('crs', 'FEI — Gestion de Portefeuille', 'Théorie moderne du portefeuille, Alpha, Beta, gestion active.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — AUDIT ET CONTRÔLE DE GESTION =====
    ('crs', 'ACG — Audit Interne', 'Normes IIA, évaluation des contrôles, rapport d\'audit.', NOW(), NOW(), @uid_root),
    ('crs', 'ACG — Audit Externe', 'Normes ISA, vérification, certificat de synthèse.', NOW(), NOW(), @uid_root),
    ('crs', 'ACG — Contrôle de Gestion', 'Budget, coûts complets, écarts, tableaux de bord.', NOW(), NOW(), @uid_root),
    ('crs', 'ACG — Gouvernance d\'Entreprise', 'Comités, SAS, COSO, compliance.', NOW(), NOW(), @uid_root),
    ('crs', 'ACG — Systèmes d\'Information d\'Audit', 'Outils audit, data analytics, ERP audit.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — GOUVERNANCE ET MARCHÉS PUBLICS =====
    ('crs', 'GMP — Marchés Publics Africains', 'OHADA, CEPMAC, UEMOA, procédures de passation.', NOW(), NOW(), @uid_root),
    ('crs', 'GMP — Négociation Contractuelle', 'Rédaction, analyse, négociation de contrats publics.', NOW(), NOW(), @uid_root),
    ('crs', 'GMP — Contrôle de la Dépense Publique', 'Cour des comptes, inspection financière, ORGAC.', NOW(), NOW(), @uid_root),
    ('crs', 'GMP — PPP et Partenariats Public-Privé', 'Structuration PPP, Viabilisation, contrat de concession.', NOW(), NOW(), @uid_root),
    ('crs', 'GMP — Digitalisation des Marchés Publics', 'Plateformes e-procurement, traçabilité, open data.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — MANAGEMENT DES RESSOURCES HUMAINES =====
    ('crs', 'MRH — Gestion Stratégique des RH', 'GPEC, alignement stratégique, transformation RH.', NOW(), NOW(), @uid_root),
    ('crs', 'MRH — Développement Organisationnel', 'Changement, culture d\'entreprise, efficacité organisationnelle.', NOW(), NOW(), @uid_root),
    ('crs', 'MRH — Gestion des Talents', 'Attraction, rétention, succession planning, leadership.', NOW(), NOW(), @uid_root),
    ('crs', 'MRH — Droit du Travail Africain', 'Code du travail OHADA, conventions collectives, jurisprudence.', NOW(), NOW(), @uid_root),
    ('crs', 'MRH — RH Analytics', 'People analytics, KPI RH, data-driven HR.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — INGÉNIERIE INFORMATIQUE (Avancé) =====
    ('crs', 'II — Intelligence Artificielle Avancée', 'Deep learning, transformer, GAN, reinforcement learning.', NOW(), NOW(), @uid_root),
    ('crs', 'II — Big Data et Data Science', 'Hadoop, Spark, pipelines, MLops.', NOW(), NOW(), @uid_root),
    ('crs', 'II — Cybersécurité Avancée', 'Pentesting avancé, reverse engineering, SOC.', NOW(), NOW(), @uid_root),
    ('crs', 'II — Architecture Cloud et DevOps', 'Microservices, Kubernetes, CI/CD, Terraform.', NOW(), NOW(), @uid_root),
    ('crs', 'II — Blockchain et Web3', 'Smart contracts, DeFi, Ethereum, DApps.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — GÉNIE MINIER =====
    ('crs', 'GM — Exploration Minière Avancée', 'Géophysique, géochimie, forage, modélisation 3D.', NOW(), NOW(), @uid_root),
    ('crs', 'GM — Métallurgie et Traitement', 'Extraction, purification, pyrométallurgie, hydrométallurgie.', NOW(), NOW(), @uid_root),
    ('crs', 'GM — Gestion Environnementale des Mines', 'Rehabilitation, tailings, eau, biodiversité.', NOW(), NOW(), @uid_root),
    ('crs', 'GM — Économie Minière', 'Évaluation de gisements, rentabilité, fiscalité minière.', NOW(), NOW(), @uid_root),
    ('crs', 'GM — Mine Digitale et Automatisation', 'IoT minier, drones, véhicules autonomes, jumeaux numériques.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — JOURNALISME (Avancé) =====
    ('crs', 'J — Journalisme d\'Investigation Avancé', 'Enquêtes internationales, sources protégées, publication.', NOW(), NOW(), @uid_root),
    ('crs', 'J — Data Journalisme', 'Python, R, visualisation, API de données.', NOW(), NOW(), @uid_root),
    ('crs', 'J — Multimédia et Narration Digitale', 'Documentaires, podcasts, storytelling interactif.', NOW(), NOW(), @uid_root),
    ('crs', 'J — Médias Africains et Analyse', 'Écosystèmes médiatiques, régulation, business model.', NOW(), NOW(), @uid_root),
    ('crs', 'J — Mémoire de Recherche', 'Recherche, rédaction, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== MASTER — RELATIONS ET AFFAIRES INTERNATIONALES (Avancé) =====
    ('crs', 'RAI — Diplomatie Avancée', 'Négociation multilatérale, sommet, protocol.', NOW(), NOW(), @uid_root),
    ('crs', 'RAI — Sécurité Mondiale', 'Prolifération, cyber-conflits, terrorisme, climate security.', NOW(), NOW(), @uid_root),
    ('crs', 'RAI — Intégration Africaine Avancée', 'ZLECAf, Union Africaine, communautés économiques régionales.', NOW(), NOW(), @uid_root),
    ('crs', 'RAI — Soft Power et Diplomatie Culturelle', 'Diplomatie publique, échange culturel, influence.', NOW(), NOW(), @uid_root),
    ('crs', 'RAI — Thèse / Mémoire de Recherche', 'Recherche appliquée, rédaction, soutenance.', NOW(), NOW(), @uid_root),

    -- ===== COURS COMMUNS / eCAMPUS =====
    ('crs', 'eCampus — Initiation aux Outils Numériques', 'Bureautique, cloud, outils de collaboration en ligne.', NOW(), NOW(), @uid_root),
    ('crs', 'eCampus — H5P: Création de Contenu', 'Cartes interactives, vidéos interactives, présentations.', NOW(), NOW(), @uid_root),
    ('crs', 'eCampus — Introduction à l\'IA pour le Business', 'ChatGPT, outils IA, prompt engineering.', NOW(), NOW(), @uid_root),
    ('crs', 'eCampus — Anglais Académique', 'Grammaire, rédaction, présentations, compréhension.', NOW(), NOW(), @uid_root),
    ('crs', 'eCampus — Méthodologie de Recherche', 'Recherche académique, citation, bibliographie.', NOW(), NOW(), @uid_root);

-- ===========================================================================
-- SECTION 6: COURSE GROUPS
-- ===========================================================================

INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES
    -- Core university groups
    ('Corps Enseignant ABS', 'Groupe officiel du corps enseignant — partage de ressources pédagogiques', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Étudiants Actifs', 'Groupe pour les étudiants inscrits et actifs', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Administration eCampus', 'Groupe admin de la plateforme eCampus', 'abs', NOW(), NOW(), '0', @uid_root),

    -- Department delegates (inspired by "E-Learning delegates from faculties" — uni-goettingen)
    ('Délégués e-Learning — Gestion des Affaires', 'Délégué e-Learning pour la licence et le MBA en gestion des affaires', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Relations Internationales', 'Délégué e-Learning pour les programmes en relations internationales', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Journalisme', 'Délégué e-Learning pour le journalisme et la communication', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Informatique', 'Délégué e-Learning pour l\'ingénierie informatique (Licence + Master)', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Géologique et Minier', 'Délégué e-Learning pour le génie géologique, civil et minier', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Finance', 'Délégué e-Learning pour les programmes de finance et audit', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Développement Durable', 'Délégué e-Learning pour le développement durable et la RSE', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Défense', 'Délégué e-Learning pour la stratégie et politique de défense', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning — Entrepreneuriat', 'Délégué e-Learning pour l\'entrepreneuriat et l\'innovation', 'abs', NOW(), NOW(), '0', @uid_root),

    -- Special interest / community groups
    ('Groupe Alumni ABS', 'Communauté des anciens étudiants — networking, événements carrière', 'abs', NOW(), NOW(), '0', @uid_root),
    ('E-Assistants Network', 'Réseau des assistants numériques eCampus', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Groupe de Recherche ABS', 'Groupes de travail et projets de recherche', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Vie Étudiante ABS', 'Associations sportives, culturelles, artistiques', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Carrière ABS', 'Networking professionnel, offres de stage et d\'emploi', 'abs', NOW(), NOW(), '0', @uid_root),
    ('English Academy Community', 'Communauté des participants à l\'English Academy', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Innovation & Startup ABS', 'Incubateur, startups, projets entrepreneuriaux', 'abs', NOW(), NOW(), '0', @uid_root);

-- ===========================================================================
-- SECTION 7: WELCOME NEWS ITEM
-- ===========================================================================

INSERT IGNORE INTO news_items (title, body, created, modified, author_id, client_id, active)
VALUES (
    'Bienvenue sur l\'eCampus ABS University Business School',
    'Nous sommes heureux de vous accueillir sur la plateforme eLearning de l'ABS University Business School, avec des campus à Bamako (Hamdallaye ACI 2000, Mali) et Accra, Ghana.

📋 Programme Complet
• 5 Licences (3 ans / 180 ECTS) — Administration des Affaires, Relations Internationales, Journalisme-Communication, Ingénierie Informatique, Génie Géologique-Civil-Minier
• 16 Masters (2 ans / 120 ECTS) — MBA, Finance Islamique, Stratégie de Défense, et plus
• English Academy — Anglais pour étudiants et professionnels
• Formation Continue et Certifications

📚 Accès aux cours et ressources
📝 Évaluations et quiz en ligne
💬 Forums et messagerie
📅 Calendrier académique et rappels
🎓 E-Portfolios et certifications
🔬 Recherche et laboratoires
💼 Carrière et stages
🌐 Communauté Alumni
📖 Bibliothèque numérique

🎓 Frais 2025-2026
Licence: 1 025 000 - 1 250 000 FCFA/an | Master: 1 500 000 FCFA/an
Candidature: 15 000 FCFA | Soutenance Licence: 80 000 FCFA | Soutenance Master: 150 000 FCFA

Inspirée par les meilleures pratiques eLearning européennes, notre plateforme intègre:
• Cours interactifs avec H5P et SCORM
• Enregistrements de cours magistraux
• Examens en ligne (e-examinations)
• Outils d'intelligence artificielle
• E-Portfolios numériques
• Média interactifs et vidéoconférences

📞 Contact: +223 78 14 14 88 | abs.mail1290@gmail.com',
    NOW(),
    NOW(),
    @uid_root,
    'abs',
    '1'
);

-- ===========================================================================
-- SECTION 8: SYSTEM SETTINGS
-- ===========================================================================

INSERT IGNORE INTO settings (setting, value, client_id) VALUES
    -- Course defaults
    ('default_course_type', 'course', 'abs'),
    ('default_course_view', 'session', 'abs'),
    ('default_enrollment_mode', 'direct', 'abs'),
    ('display_language', 'fr', 'abs'),
    ('default_timezone', 'Africa/Algiers', 'abs'),
    ('date_format', 'd.m.Y', 'abs'),
    ('time_format', 'H:i', 'abs'),
    ('grade_scale_max', '20', 'abs'),
    ('certificate_language', 'fr', 'abs'),

    -- Registration
    ('enable_self_registration', '1', 'abs'),
    ('require_email_verification', '1', 'abs'),
    ('show_password_reset', '1', 'abs'),
    ('session_timeout', '3600', 'abs'),
    ('max_upload_size', '256', 'abs'),

    -- SSO / SAML
    ('saml_enabled', '0', 'abs'),
    ('sso_sync_on_login', '1', 'abs'),
    ('saml_create_users', '1', 'abs'),
    ('saml_update_user_attributes', '1', 'abs'),

    -- Assessment
    ('assessment_allow_self_assessment', '1', 'abs'),
    ('assessment_show_results_immediately', '1', 'abs'),
    ('assessment_allow_multiple_attempts', '1', 'abs'),

    -- Media & Tools
    ('media_library_enabled', '1', 'abs'),
    ('repository_scorm_enabled', '1', 'abs'),
    ('repository_h5p_enabled', '1', 'abs'),
    ('repository_ims_enabled', '1', 'abs'),
    ('repository_adaptive_enabled', '1', 'abs'),
    ('eportfolio_enabled', '1', 'abs'),
    ('interactive_video_enabled', '1', 'abs'),
    ('video_conference_enabled', '1', 'abs'),

    -- Communication
    ('email_notifications_enabled', '1', 'abs'),
    ('notify_new_message', '1', 'abs'),
    ('notify_course_status', '1', 'abs'),
    ('notify_task_reminder', '1', 'abs'),
    ('notify_assessment_result', '1', 'abs'),
    ('notify_calendar_event', '1', 'abs'),
    ('notify_user_registered', '1', 'abs'),

    -- Security
    ('password_min_length', '8', 'abs'),
    ('password_require_uppercase', '1', 'abs'),
    ('password_require_lowercase', '1', 'abs'),
    ('password_require_number', '1', 'abs'),
    ('account_lockout_enabled', '1', 'abs'),
    ('account_lockout_max_attempts', '5', 'abs'),
    ('account_lockout_duration', '900', 'abs'),
    ('session_cookie_httponly', '1', 'abs'),
    ('session_cookie_secure', '1', 'abs'),
    ('csrf_enabled', '1', 'abs'),
    ('registration_captcha', '1', 'abs'),

    -- Data Protection (GDPR)
    ('gdpr_enabled', '1', 'abs'),
    ('gdpr_data_retention_days', '730', 'abs'),
    ('ip_anonymization', '1', 'abs'),
    ('cookie_consent', '1', 'abs'),

    -- Storage
    ('storage_limit_per_user', '1024', 'abs'),
    ('storage_limit_per_course', '5120', 'abs'),
    ('trash_retention_days', '30', 'abs'),
    ('trash_auto_purge', '1', 'abs'),

    -- Badges (Learning achievements)
    ('badges_enabled', '1', 'abs'),
    ('badges_allow_self_nomination', '0', 'abs'),

    -- Calendar (Personal Workspace)
    ('calendar_enabled', '1', 'abs'),
    ('calendar_default_view', 'month', 'abs'),

    -- Contacts (Communication)
    ('contacts_enabled', '1', 'abs'),
    ('contacts_show_email', '1', 'abs'),

    -- Mail (Communication)
    ('mail_enabled', '1', 'abs'),
    ('mail_from_name', 'ABS eCampus', 'abs'),
    ('mail_from_address', 'noreply@abs-univ.com', 'abs'),
    ('mail_notify_on_message', '1', 'abs'),

    -- News (Communication)
    ('news_enabled', '1', 'abs'),
    ('news_items_per_page', '10', 'abs'),

    -- Comments (Communication)
    ('comments_enabled', '1', 'abs'),
    ('comments_allow_anonymous', '0', 'abs'),

    -- Profile and Privacy
    ('profile_public_by_default', '0', 'abs'),
    ('privacy_show_online_status', '1', 'abs'),
    ('privacy_allow_contact_requests', '1', 'abs'),

    -- Voting
    ('voting_enabled', '1', 'abs'),
    ('voting_allow_multiple_votes', '0', 'abs'),

    -- Blogs
    ('blogs_enabled', '1', 'abs'),
    ('blogs_allow_comments', '1', 'abs'),

    -- Booking pool
    ('booking_enabled', '1', 'abs'),
    ('booking_allow_self_booking', '1', 'abs'),

    -- Chat
    ('chat_enabled', '1', 'abs'),

    -- Data Collection
    ('data_collection_enabled', '1', 'abs'),

    -- Forums
    ('forums_enabled', '1', 'abs'),
    ('forums_allow_anonymous', '0', 'abs'),

    -- Files
    ('files_enabled', '1', 'abs'),
    ('files_allow_public_download', '0', 'abs'),

    -- Dashboard
    ('dashboard_enabled', '1', 'abs'),
    ('dashboard_show_course_overview', '1', 'abs');

-- ===========================================================================
-- SECTION 9: SAML GROUP MAPPINGS (for Supabase IdP integration)
-- ===========================================================================

-- Admin group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Admins', 'Groupe SAML : administrateurs identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- Teacher group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Teachers', 'Groupe SAML : enseignants identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- Student group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Students', 'Groupe SAML : étudiants identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- TA group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Teaching Assistants', 'Groupe SAML : assistants pédagogiques identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- Alumni group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Alumni', 'Groupe SAML : anciens étudiants', 'abs', NOW(), NOW(), '0', @uid_root);

-- Researcher group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Researchers', 'Groupe SAML : chercheurs', 'abs', NOW(), NOW(), '0', @uid_root);

-- E-Assistant group
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML E-Assistants', 'Groupe SAML : assistants numériques identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- ===========================================================================
-- END OF SETUP SCRIPT
-- ===========================================================================
