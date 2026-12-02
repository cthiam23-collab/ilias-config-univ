-- ===========================================================================
-- ILIAS Post-Setup Script - ABS University Business School
-- Comprehensive role hierarchy, accounts, organization, courses, and tools
-- Inspired by Georg-August-Universität Göttingen eCampus sitemap
--
-- Run AFTER ILIAS installation:
--   docker exec ilias-mysql mysql -u root -p"${MYSQL_ROOT_PASSWORD}" ilias_abs < ilias-setup-roles.sql
-- ===========================================================================

USE ilias_abs;

-- ===========================================================================
-- SECTION 1: ROLE HIERARCHY
-- ===========================================================================
-- ILIAS default roles: Administrator (role_id=1), User, Guest
-- We add all missing university-specific roles.

-- 1a. Co-Administrator (extended platform admin)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Co-Administrator',
    'Co-administrateur de la plateforme eCampus - Gestion complète avec droits étendus',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_coadmin = (SELECT role_id FROM roles WHERE title = 'Co-Administrator' AND client_id = 'abs' LIMIT 1);

-- Grant most Administrator permissions (minus client deletion)
INSERT IGNORE INTO roles_permissions (role_id, obj_id, perm)
SELECT @role_coadmin, obj_id, perm FROM roles_permissions
WHERE role_id = (SELECT role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1)
  AND NOT EXISTS (
      SELECT 1 FROM roles_permissions WHERE role_id = @role_coadmin AND obj_id = roles_permissions.obj_id
  );
DELETE FROM roles_permissions
WHERE role_id = @role_coadmin AND obj_id = (SELECT obj_id FROM ilias_objects WHERE title = 'Client Administration' LIMIT 1);

-- 1b. Course Administrator (manages a specific course/department)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Course Administrator',
    'Administrateur de cours - Gestion des cours, participants et contenus d\'un département',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_course_admin = (SELECT role_id FROM roles WHERE title = 'Course Administrator' AND client_id = 'abs' LIMIT 1);

-- 1c. Teacher / Instructor (content creator, grader, course manager)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Teacher',
    'Enseignant / Professeur - Création de contenu, évaluation, gestion des participants',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_teacher = (SELECT role_id FROM roles WHERE title = 'Teacher' AND client_id = 'abs' LIMIT 1);

-- 1d. Teaching Assistant (grade, moderate, cannot delete course)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Teaching Assistant',
    'Assistant pédagogique - Évaluation, modération forums, support aux étudiants',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_ta = (SELECT role_id FROM roles WHERE title = 'Teaching Assistant' AND client_id = 'abs' LIMIT 1);

-- 1e. Class Representative (student delegate)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Class Representative',
    'Délégué(e) de classe - Interface entre étudiants et enseignant',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_classrep = (SELECT role_id FROM roles WHERE title = 'Class Representative' AND client_id = 'abs' LIMIT 1);

-- 1f. Site Administrator (manages sites/categories, not whole platform)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Site Administrator',
    'Administrateur de site - Gestion des catégories et sites secondaires',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_siteadmin = (SELECT role_id FROM roles WHERE title = 'Site Administrator' AND client_id = 'abs' LIMIT 1);

-- 1g. Alumni (lifetime access to resources, no active courses)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Alumni',
    'Ancien(ne) étudiant(e) - Accès permanent aux ressources et à la communauté',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_alumni = (SELECT role_id FROM roles WHERE title = 'Alumni' AND client_id = 'abs' LIMIT 1);

-- 1h. Helpdesk / Support (ticket management, user support)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Helpdesk',
    'Support technique eCampus - Gestion des tickets, assistance utilisateurs',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_helpdesk = (SELECT role_id FROM roles WHERE title = 'Helpdesk' AND client_id = 'abs' LIMIT 1);

-- 1i. E-Assistant (student assistant for digital tools, inspired by uni-goettingen)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'E-Assistant',
    'Assistant numérique - Support aux cours en ligne, modération outils numériques',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_eassistant = (SELECT role_id FROM roles WHERE title = 'E-Assistant' AND client_id = 'abs' LIMIT 1);

-- 1j. Researcher (faculty research projects, labs)
INSERT IGNORE INTO roles (title, description, client_id, created, modified, deleted, obj_id)
VALUES (
    'Researcher',
    'Chercheur(euse) - Projets de recherche, laboratoires, publications',
    'abs', NOW(), NOW(), '0', 0
);
SET @role_researcher = (SELECT role_id FROM roles WHERE title = 'Researcher' AND client_id = 'abs' LIMIT 1);

-- ===========================================================================
-- SECTION 2: ADMIN & DEMO USER ACCOUNTS
-- ===========================================================================

-- 2a. Primary Root Administrator
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'root',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltRoot$rootHashPlaceholder',
    'Root', 'Administrator', 'root@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_root = (SELECT usr_id FROM usr_data WHERE login = 'root' LIMIT 1);

-- 2b. Co-Administrator
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'coadmin',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltCoadmin$coadminHashPlaceholder',
    'Co-Admin', 'ABS University', 'coadmin@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_coadmin = (SELECT usr_id FROM usr_data WHERE login = 'coadmin' LIMIT 1);

-- 2c. ILIAS Default Super-Admin (ILIAS convention)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'iliasadmin',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltIlias$IliasHashPlaceholder',
    'ILIAS', 'Super Admin', 'iliasadmin@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_iliasadmin = (SELECT usr_id FROM usr_data WHERE login = 'iliasadmin' LIMIT 1);

-- 2d. Demo Professor / Instructor
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'professor',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltProf$ProfHashPlaceholder',
    'Demo', 'Professor', 'professor@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_professor = (SELECT usr_id FROM usr_data WHERE login = 'professor' LIMIT 1);

-- 2e. Demo Teaching Assistant
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'ta_demo',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltTa$TaHashPlaceholder',
    'Demo', 'Teaching Assistant', 'ta@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_ta = (SELECT usr_id FROM usr_data WHERE login = 'ta_demo' LIMIT 1);

-- 2f. Demo Student (test SSO/SAML)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'student',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltStu$StuHashPlaceholder',
    'Demo', 'Student', 'student@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_student = (SELECT usr_id FROM usr_data WHERE login = 'student' LIMIT 1);

-- 2g. Helpdesk / Support
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'helpdesk',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltHelp$HelpHashPlaceholder',
    'Help', 'Desk', 'helpdesk@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_helpdesk = (SELECT usr_id FROM usr_data WHERE login = 'helpdesk' LIMIT 1);

-- 2h. Alumni Representative
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'alumni',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltAlum$AlumHashPlaceholder',
    'Alumni', 'Representative', 'alumni@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_alumni = (SELECT usr_id FROM usr_data WHERE login = 'alumni' LIMIT 1);

-- 2i. E-Assistant (digital tools support)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'eassistant',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltEA$EAHashPlaceholder',
    'E-Assistant', 'Digital Support', 'eassistant@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_eassistant = (SELECT usr_id FROM usr_data WHERE login = 'eassistant' LIMIT 1);

-- 2j. Class Representative (student delegate)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES (
    'classrep',
    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltCR$CRHashPlaceholder',
    'Class', 'Representative', 'classrep@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'
);
SET @uid_classrep = (SELECT usr_id FROM usr_data WHERE login = 'classrep' LIMIT 1);

-- 2k. Department Heads (one per faculty — replace with real names later)
INSERT IGNORE INTO usr_data (login, password, firstname, lastname, email, lang, created, modified, auth_method, deleted, active, property_count)
VALUES
    ('dept_ba',      '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head BA',      'ba-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_fin',     '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Finance', 'fin-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_mkt',     '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Marketing', 'mkt-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_hr',      '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head HR',      'hr-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_ib',      '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Int Bus', 'ib-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_law',     '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Law',     'law-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0'),
    ('dept_econ',    '$argon2id$v=19$m=65536,t=4,p=1$AbsUniSaltDept$DeptHashPlaceholder', 'Dept', 'Head Econ',    'econ-dept@ecampus.abs-univ.com', 'fr', NOW(), NOW(), 'passwd', '0', '1', '0');
SET @uid_dept_ba      = (SELECT usr_id FROM usr_data WHERE login = 'dept_ba'      LIMIT 1);
SET @uid_dept_fin     = (SELECT usr_id FROM usr_data WHERE login = 'dept_fin'     LIMIT 1);
SET @uid_dept_mkt     = (SELECT usr_id FROM usr_data WHERE login = 'dept_mkt'     LIMIT 1);
SET @uid_dept_hr      = (SELECT usr_id FROM usr_data WHERE login = 'dept_hr'      LIMIT 1);
SET @uid_dept_ib      = (SELECT usr_id FROM usr_data WHERE login = 'dept_ib'      LIMIT 1);
SET @uid_dept_law     = (SELECT usr_id FROM usr_data WHERE login = 'dept_law'     LIMIT 1);
SET @uid_dept_econ    = (SELECT usr_id FROM usr_data WHERE login = 'dept_econ'    LIMIT 1);

-- ===========================================================================
-- SECTION 3: ROLE ASSIGNMENTS
-- ===========================================================================

-- Platform admins
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_root, role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_coadmin, @role_coadmin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_iliasadmin, role_id FROM roles WHERE title = 'Administrator' AND client_id = 'abs' LIMIT 1;

-- Demo accounts with their roles
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_professor, @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_ta, @role_ta;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_student, (SELECT role_id FROM roles WHERE title = 'User' AND client_id = 'abs' LIMIT 1);
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_helpdesk, @role_helpdesk;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_alumni, @role_alumni;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_eassistant, @role_eassistant;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_classrep, @role_classrep;

-- Department heads get Course Administrator + Teacher roles
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ba,      @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ba,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_fin,     @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_fin,     @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_mkt,     @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_mkt,     @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_hr,      @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_hr,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ib,      @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_ib,      @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_law,     @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_law,     @role_teacher;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_econ,    @role_course_admin;
INSERT IGNORE INTO usr_role (usr_id, role_id) SELECT @uid_dept_econ,    @role_teacher;

-- ===========================================================================
-- SECTION 4: ORGANIZATIONAL CATEGORIES
-- Inspired by uni-goettingen.de eCampus sitemap structure:
-- Learning | Teaching | Examination | Events | Tools | AI | Concept | People
-- ===========================================================================

-- 4a. Main eCampus Category
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES ('cat', 'ABS University eCampus', 'Catégorie principale de l\'eCampus - Plateforme eLearning complète', NOW(), NOW(), @uid_root);
SET @main_cat = LAST_INSERT_ID();

-- 4b. FACULTIES (Study Programs - "Learning" inspired)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Faculté - Gestion des Affaires', 'Programmes de licence, master et MBA en administration des affaires', NOW(), NOW(), @uid_root),
    ('cat', 'Faculté - Finance', 'Programmes en finance, comptabilité, audit et contrôle de gestion', NOW(), NOW(), @uid_root),
    ('cat', 'Faculté - Marketing', 'Programmes en marketing digital, communication et branding', NOW(), NOW(), @uid_root),
    ('cat', 'Faculté - Ressources Humaines', 'Programmes en gestion des talents, développement organisationnel', NOW(), NOW(), @uid_root),
    ('cat', 'Faculté - Commerce International', 'Programmes en commerce international, logistique, relations internationales', NOW(), NOW(), @uid_root),
    ('cat', 'Faculté - Droit des Affaires', 'Programmes en droit commercial, contrats, propriété intellectuelle', NOW(), NOW(), @uid_root),
    ('cat', 'Faculté - Économie', 'Programmes en économie, sciences sociales, data analysis', NOW(), NOW(), @uid_root);

-- 4c. CONTINUING EDUCATION & CERTIFICATIONS ("Online courses for students" from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Formation Continue', 'Certifications professionnelles, MOOCs, micro-certifications', NOW(), NOW(), @uid_root),
    ('cat', 'OER - Ressources Éducatives Ouvertes', 'Cours libres et open educational resources', NOW(), NOW(), @uid_root),
    ('cat', 'Programmes Executive', 'Formations courtes pour professionnels en activité', NOW(), NOW(), @uid_root),
    ('cat', 'Bootcamps & Workshops', 'Programmes intensifs courts en compétences numériques', NOW(), NOW(), @uid_root);

-- 4d. DIGITAL LEARNING TOOLS ("Teaching" section from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Outils Numériques', 'Vue d\'ensemble des outils numériques disponibles (H5P, SCORM, H5P)', NOW(), NOW(), @uid_root),
    ('cat', 'Enregistrements de Cours', 'Cours magistraux enregistrés, vidéos, screencasts', NOW(), NOW(), @uid_root),
    ('cat', 'E-Portfolios', 'Portfolios numériques étudiants et enseignants', NOW(), NOW(), @uid_root),
    ('cat', 'Modules d\'Apprentissage Interactif', 'Vidéos interactives, cartes d\'apprentissage, jeux en salle de classe', NOW(), NOW(), @uid_root),
    ('cat', 'Salles de Cours Numériques', 'Séances en direct, vidéoconférences, tableaux blancs interactifs', NOW(), NOW(), @uid_root),
    ('cat', 'Médiathèque eCampus', 'Serveur média, illustrations, podcasts audio', NOW(), NOW(), @uid_root),
    ('cat', 'Intelligence Artificielle', 'Chatbot IA académique, outils IA pour l\'apprentissage', NOW(), NOW(), @uid_root);

-- 4e. EXAMINATION HUB ("Examination" section from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Centre d\'Évaluations', 'Portail central des examens et évaluations', NOW(), NOW(), @uid_root),
    ('cat', 'Banque de Questions', 'Questionnaires par matière, examens précédents', NOW(), NOW(), @uid_root),
    ('cat', 'Examens en Ligne', 'Salles d\'examen, modalités, calendrier des e-examinations', NOW(), NOW(), @uid_root),
    ('cat', 'Grading & Résultats', 'Rubriques de notation, bulletins, statistiques', NOW(), NOW(), @uid_root),
    ('cat', 'Devoir & Exercices', 'Soumissions, deadlines, feedback, exercices notés', NOW(), NOW(), @uid_root),
    ('cat', 'Rapports d\'Expérience - Examens', 'Retours d\'expérience sur les e-examinations', NOW(), NOW(), @uid_root);

-- 4f. EVENTS & COMMUNITY ("Events" + "News & Projects" from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Événements eCampus', 'Ateliers, webinaires, conférences, hackathons', NOW(), NOW(), @uid_root),
    ('cat', 'Projet & Innovation', 'Bourses d\'innovation, projets étudiants, concours', NOW(), NOW(), @uid_root),
    ('cat', 'Vie Étudiante', 'Associations, clubs, sport, culture, événements sociaux', NOW(), NOW(), @uid_root),
    ('cat', 'Association des Étudiants', 'Groupe officiel des étudiants ABS University', NOW(), NOW(), @uid_root),
    ('cat', 'Anciens Élèves (Alumni)', 'Communauté alumni, networking, career events', NOW(), NOW(), @uid_root),
    ('cat', 'Actualités & Projets', 'Annonces, nouvelles de la plateforme, projets spéciaux', NOW(), NOW(), @uid_root);

-- 4g. RESEARCH & LABS ("People & Structures" + research from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Recherche & Laboratoires', 'Projets de recherche, publications, groupes de travail', NOW(), NOW(), @uid_root),
    ('cat', 'Départements Académiques', 'Structures par département, délégués e-Learning', NOW(), NOW(), @uid_root),
    ('cat', 'Centre de Ressources Pédagogiques', 'Outils et méthodologies pour les enseignants', NOW(), NOW(), @uid_root);

-- 4h. STUDENT SERVICES ("Organisation" + support from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Services Étudiants', 'Orientation, inscriptions, guides, formulaires', NOW(), NOW(), @uid_root),
    ('cat', 'Carrière & Stage', 'Offres de stage, emplois, ateliers CV, entreprises partenaires', NOW(), NOW(), @uid_root),
    ('cat', 'Bibliothèque Numérique', 'Thèses, manuels, livres numériques, base de données', NOW(), NOW(), @uid_root),
    ('cat', 'Support Technique', 'Documentation, tutoriels, FAQ, base de connaissances', NOW(), NOW(), @uid_root),
    ('cat', 'Protection des Données', 'Politique de confidentialité, mentions légales, cookies', NOW(), NOW(), @uid_root);

-- 4i. PLATFORM CONCEPT & IT SERVICES ("Concept" + "Service" from sitemap)
INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    ('cat', 'Concept e-Learning', 'Politique e-Learning, cadre pédagogique, standards', NOW(), NOW(), @uid_root),
    ('cat', 'IT Services', 'Services informatiques, accès, numéros utiles', NOW(), NOW(), @uid_root),
    ('cat', 'Équipe eCampus', 'Contact, équipe projet, comité de pilotage', NOW(), NOW(), @uid_root),
    ('cat', 'FAQ eCampus', 'Questions fréquentes, guides utilisateurs', NOW(), NOW(), @uid_root);

-- ===========================================================================
-- SECTION 5: DEMO COURSES (one per faculty + extras)
-- ===========================================================================

INSERT IGNORE INTO ilias_objects (type, title, description, created, modified, owner_id)
VALUES
    -- Business Administration
    ('crs', 'Fondamentaux de la Gestion des Affaires', 'Cours introductif : management, organisation, stratégie d\'entreprise', NOW(), NOW(), @uid_root),
    ('crs', 'Leadership & Gestion d\'Équipe', 'Théories du leadership, management situationnel, cohésion d\'équipe', NOW(), NOW(), @uid_root),
    ('crs', 'Entrepreneuriat & Innovation', 'Créer et lancer une startup : business model, lean startup', NOW(), NOW(), @uid_root),

    -- Finance
    ('crs', 'Analyse Financière', 'États financiers, ratios, valorisation d\'entreprise', NOW(), NOW(), @uid_root),
    ('crs', 'Comptabilité Générale', 'Plan comptable, écritures comptables, bilans', NOW(), NOW(), @uid_root),
    ('crs', 'Finance d\'Entreprise', 'Investissement, financement, gestion de trésorerie', NOW(), NOW(), @uid_root),

    -- Marketing
    ('crs', 'Marketing Digital Avancé', 'SEO/SEM, social media marketing, analytics, growth hacking', NOW(), NOW(), @uid_root),
    ('crs', 'Brand Management & Communication', 'Stratégie de marque, identité visuelle, communication intégrée', NOW(), NOW(), @uid_root),
    ('crs', 'Études de Marché', 'Méthodologie, enquête terrain, analyse statistique', NOW(), NOW(), @uid_root),

    -- HR
    ('crs', 'Gestion Stratégique des Ressources Humaines', 'Planification, recrutement, développement des compétences', NOW(), NOW(), @uid_root),
    ('crs', 'Paie & Droit Social', 'Gestion de la paie, contrats, conventions collectives', NOW(), NOW(), @uid_root),

    -- International Business
    ('crs', 'Commerce International', 'Incotems, douanes, logistique internationale, FDI', NOW(), NOW(), @uid_root),
    ('crs', 'Marketing Interculturel', 'Adaptation des marchés, cross-cultural management', NOW(), NOW(), @uid_root),

    -- Business Law
    ('crs', 'Droit des Affaires', 'Contrats commerciaux, sociétés, propriété intellectuelle', NOW(), NOW(), @uid_root),
    ('crs', 'Droit du Commerce International', 'CIV, CCI, arbitrage, distribution internationale', NOW(), NOW(), @uid_root),

    -- Economics
    ('crs', 'Microéconomie', 'Théorie du consommateur, offre et demande, concurrence', NOW(), NOW(), @uid_root),
    ('crs', 'Macroéconomie & Politiques Publiques', 'PIB, inflation, politique monétaire, budgétaire', NOW(), NOW(), @uid_root),

    -- Digital Tools / OER
    ('crs', 'Initiation au Numérique', 'Outils numériques essentiels : bureautique, cloud, collaboration', NOW(), NOW(), @uid_root),
    ('crs', 'H5P - Création de Contenu Interactif', 'Atelier pratique : cartes, vidéos interactives, présentations', NOW(), NOW(), @uid_root),
    ('crs', 'Introduction à l\'IA pour le Business', 'ChatGPT, outils IA, prompt engineering appliqués', NOW(), NOW(), @uid_root),

    -- Continuing Education
    ('crs', 'Certification Excel Avancé', 'Tableaux croisés, macros, power query, dashboards', NOW(), NOW(), @uid_root),
    ('crs', 'Certification Marketing Digital', 'Google Analytics, Ads, Facebook Blueprint', NOW(), NOW(), @uid_root),

    -- Career
    ('crs', 'Atelier CV & Lettre de Motivation', 'Construction du profil, réseaux professionnels', NOW(), NOW(), @uid_root),
    ('crs', 'Préparation aux Entretien d\'Embauche', 'Simulations, pitch, gestion du stress', NOW(), NOW(), @uid_root);

-- ===========================================================================
-- SECTION 6: COURSE GROUPS
-- ===========================================================================

INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES
    -- Core university groups
    ('Corps Enseignant ABS', 'Groupe officiel du corps enseignant - partage de ressources', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Étudiants Actifs', 'Groupe pour les étudiants inscrits et actifs', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Administration eCampus', 'Groupe admin de la plateforme eCampus', 'abs', NOW(), NOW(), '0', @uid_root),

    -- Department groups (inspired by "E-Learning delegates from faculties")
    ('Délégués e-Learning - Gestion', 'Délégué e-Learning pour la faculté de gestion', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning - Finance', 'Délégué e-Learning pour la faculté de finance', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning - Marketing', 'Délégué e-Learning pour la faculté de marketing', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning - RH', 'Délégué e-Learning pour la faculté des RH', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning - Commerce Int.', 'Délégué e-Learning pour le commerce international', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning - Droit', 'Délégué e-Learning pour le droit des affaires', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Délégués e-Learning - Économie', 'Délégué e-Learning pour l\'économie', 'abs', NOW(), NOW(), '0', @uid_root),

    -- Special interest / community groups
    ('Groupe Alumni ABS', 'Communauté des anciens étudiants', 'abs', NOW(), NOW(), '0', @uid_root),
    ('E-Assistants Network', 'Réseau des assistants numériques eCampus', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Groupe de Recherche ABS', 'Groupes de travail et projets de recherche', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Vie Étudiante ABS', 'Associations sportives, culturelles, artistiques', 'abs', NOW(), NOW(), '0', @uid_root),
    ('Carriere ABS', 'Networking professionnel, offres de stage', 'abs', NOW(), NOW(), '0', @uid_root);

-- ===========================================================================
-- SECTION 7: WELCOME NEWS ITEM
-- ===========================================================================

INSERT IGNORE INTO news_items (title, body, created, modified, author_id, client_id, active)
VALUES (
    'Bienvenue sur l\'eCampus ABS University',
    'Nous sommes heureux de vous accueillir sur la plateforme eLearning de l'ABS University Business School.

Cette plateforme vous permettra d'accéder à vos cours, de passer des évaluations, de collaborer avec vos camarades et enseignants, et de suivre votre progression.

📚 Accès aux cours et ressources
📝 Évaluations et quiz en ligne
💬 Forums et messagerie
📅 Calendrier et rappels
🎓 E-Portfolios et certifications
🔬 Recherche et laboratoires
💼 Carrière et stages
🌐 Communauté Alumni

Inspirée par les meilleures pratiques eLearning européennes, notre plateforme intègre :
• Cours interactifs avec H5P et SCORM
• Enregistrements de cours magistraux
• Examens en ligne (e-examinations)
• Outils d'intelligence artificielle
• E-Portfolios numériques
• Médias interactifs et vidéoconférences

Pour toute assistance, contactez-nous à support@ecampus.abs-univ.com',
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
    ('trash_auto_purge', '1', 'abs');

-- ===========================================================================
-- SECTION 9: SAML GROUP MAPPINGS (for Supabase IdP integration)
-- ===========================================================================
-- These groups are referenced in client.ini.php [saml] and [sso] sections
-- They should match SAML groups provisioned in Supabase/IdP

-- Admin group (maps to saml_group_admin in client.ini.php)
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Admins', 'Groupe SAML : administrateurs identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- Teacher group (maps to saml_group_teacher)
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Teachers', 'Groupe SAML : enseignants identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- Student group (maps to saml_group_student)
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Students', 'Groupe SAML : étudiants identifiés via IdP', 'abs', NOW(), NOW(), '0', @uid_root);

-- Alumni group (SAML)
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Alumni', 'Groupe SAML : anciens étudiants', 'abs', NOW(), NOW(), '0', @uid_root);

-- Researcher group (SAML)
INSERT IGNORE INTO groups (title, description, client_id, created, modified, deleted, owner_id)
VALUES ('SAML Researchers', 'Groupe SAML : chercheurs', 'abs', NOW(), NOW(), '0', @uid_root);
