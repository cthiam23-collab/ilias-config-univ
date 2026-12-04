; ===========================================================================
; ILIAS Client Configuration - ABS University Business School (Docker)
; Auto-generated at runtime by docker-entrypoint.sh
; Use as reference/template only
; ===========================================================================

[general]
client_id = "abs"
client_display_name = "ABS University Business School - eCampus"
client_short_name = "ABS eCampus"
client_logo = "images/abs-logo.png"
client_description = "Plateforme eLearning de l'ABS University Business School"
client_support_email = "support@ecampus.abs-univ.com"

[login]
login_title = "ABS University Business School"
login_subtitle = "eCampus - Plateforme d'Enseignement à Distance"
login_hide_client_selection = "1"
login_show_password_reset = "1"
login_show_registration = "1"
registration_mode = "mail"
registration_require_email_verification = "1"
registration_auto_approve = "0"
registration_mail_subject = "Bienvenue sur l'eCampus ABS University"

[course]
course_default_enrollment = "direct"
course_allow_self_enrollment = "1"
course_self_enrollment_requires_approval = "0"
course_max_participants = "0"
course_default_visibility = "logged_in"
course_show_description = "1"

[users]
user_default_role = "user"
user_available_departments = "Business Administration,Finance,Marketing,Human Resources,International Business,Law,Economics"
profile_show_email = "1"
profile_show_phone = "1"
profile_show_address = "1"
profile_show_avatar = "1"

[assessment]
assessment_default_grade_scale = "0-20"
assessment_allow_self_assessment = "1"
assessment_show_results_immediately = "1"
assessment_allow_multiple_attempts = "1"
assessment_default_time_limit = "0"
assessment_randomize_questions = "0"

[communication]
forum_allow_attachments = "1"
forum_max_attachments = "5"
forum_max_attachment_size = "10"
forum_default_sort = "creation_date_desc"
news_allow_comments = "1"
news_max_items = "5"
wiki_allow_editing = "1"
wiki_allow_version_history = "1"

[media]
media_library_enabled = "1"
media_library_max_size = "500"
video_html5_enabled = "1"
video_max_duration = "3600"
audio_html5_enabled = "1"
audio_max_duration = "1800"

[storage]
storage_limit_per_user = "1024"
storage_limit_per_course = "5120"
trash_retention_days = "30"
trash_auto_purge = "1"

[layout]
system_style = "Roxis"
enable_system_styles = "1"
default_language = "fr"

[plugin]
plugins_enabled = "scorm2004,h5p,forum,calendar,tasks,glossary,quiz,portfolio,chatroom,webdav,mail,news,blog,wiki,exercise,surveymanager,certificate,open_url,learning_context,repository,group,feedback"

[sso]
sso_enabled = "0"
sso_server = "ldap.abs-univ.com"
sso_port = "389"
sso_base_dn = "dc=abs-univ,dc=com"
sso_user_dn_template = "uid=%s,ou=users,dc=abs-univ,dc=com"
sso_bind_user = "cn=admin,dc=abs-univ,dc=com"
sso_search_filter = "(&(objectClass=inetOrgPerson)(uid=%s))"
sso_sync_on_login = "1"
sso_attribute_map_login = "uid"
sso_attribute_map_firstname = "givenName"
sso_attribute_map_lastname = "sn"
sso_attribute_map_email = "mail"
sso_attribute_map_department = "ou"
sso_group_dn = "ou=groups,dc=abs-univ,dc=com"
sso_group_search_filter = "(memberUid=%s)"
sso_group_admin = "cn=admins,ou=groups,dc=abs-univ,dc=com"
sso_group_teacher = "cn=teachers,ou=groups,dc=abs-univ,dc=com"
sso_group_student = "cn=students,ou=groups,dc=abs-univ,dc=com"
sso_group_ta = "cn=teaching-assistants,ou=groups,dc=abs-univ,dc=com"
sso_group_alumni = "cn=alumni,ou=groups,dc=abs-univ,dc=com"
sso_group_researcher = "cn=researchers,ou=groups,dc=abs-univ,dc=com"
sso_group_eassistant = "cn=e-assistants,ou=groups,dc=abs-univ,dc=com"

[saml]
; SAML SP configuration — set ILIAS_SAML_ENABLED=1 and fill IdP metadata when ready
; These values can be overridden via environment variables (see .env / docker-entrypoint.sh)
saml_enabled = "0"
saml_idp_entity_id = "https://supabase.com/guest/project/YOUR_PROJECT_ID"
saml_idp_sso_login_url = "https://YOUR_PROJECT_ID.supabase.co/auth/v1/saml"
saml_idp_sso_logout_url = ""
saml_idp_x509_cert = ""
saml_sp_entity_id = "https://ecampus.abs-univ.com/saml/metadata"
saml_sp_assertion_consumer_service = "https://ecampus.abs-univ.com/saml/acs"
saml_sp_single_logout_service = "https://ecampus.abs-univ.com/saml/sls"
saml_nameid_format = "urn:oasis:names:tc:SAML:2.0:nameid-format:persistent"
saml_sign_assertions = "1"
saml_sign_responses = "0"
saml_name_attribute = "email"
saml_attribute_map_login = "uid"
saml_attribute_map_firstname = "givenName"
saml_attribute_map_lastname = "familyName"
saml_attribute_map_email = "email"
; NOTE: These attribute names must match what Supabase IdP sends in SAML assertions.
; Supabase commonly sends: givenName, familyName, email, uid. Adjust if your IdP uses
; different names (e.g., firstName, lastName, user.email).
saml_create_users = "1"
saml_update_user_attributes = "1"

; SAML group mappings → ILIAS roles (mapped via SAML groups provisioned in Supabase IdP)
; saml_group_<name> identifies the SAML group name from the IdP
; These groups must be created in Supabase and matched to SAML assertions
saml_group_admin = "saml_admins"
saml_group_teacher = "saml_teachers"
saml_group_student = "saml_students"
saml_group_ta = "saml_teaching_assistants"
saml_group_alumni = "saml_alumni"
saml_group_researcher = "saml_researchers"
saml_group_eassistant = "saml_eassistants"

; SAML group → ILIAS role binding (group_name → role_title)
saml_group_bind_admin = "SAML Admins"
saml_group_bind_teacher = "SAML Teachers"
saml_group_bind_student = "SAML Students"
saml_group_bind_ta = "Teaching Assistant"
saml_group_bind_alumni = "SAML Alumni"
saml_group_bind_researcher = "SAML Researchers"
saml_group_bind_eassistant = "E-Assistant"

[security]
registration_captcha = "1"
captcha_type = "recaptcha"
recaptcha_site_key = ""
recaptcha_secret_key = ""
password_min_length = "8"
password_require_uppercase = "1"
password_require_lowercase = "1"
password_require_number = "1"
password_require_special = "0"
account_lockout_enabled = "1"
account_lockout_max_attempts = "5"
account_lockout_duration = "900"
csrf_enabled = "1"

[cron]
cron_jobs_enabled = "1"
cron_user = "admin"
cron_client = "abs"

[skills]
skills_enabled = "1"
skills_visibility = "all"
skills_rating_scale = "1-5"
skills_can_self_assess = "1"
skills_can_request_validation = "1"

[competencies]
competencies_enabled = "1"
competency_assessment_method = "self_and_peer"
competency_show_progress = "1"
competency_auto_advance = "0"

[grade_scale]
grade_scale_default = "0-20"
grade_scale_pass_threshold = "10"
grade_scale_display_decimals = "2"
grade_scale_letters_enabled = "1"

[learning_progress]
learning_progress_enabled = "1"
learning_progress_show_percentage = "1"
learning_progress_estimate_time = "1"
learning_progress_track_time_spent = "1"

[portfolio]
portfolio_enabled = "1"
portfolio_max_size_per_user = "500"
portfolio_sharing_enabled = "1"
portfolio_public_access = "0"

[survey]
survey_enabled = "1"
survey_anonymous = "1"
survey_results_visible_after_close = "1"
survey_email_invite = "1"

[certificate]
certificate_enabled = "1"
certificate_template_dir = "/var/www/ilias/templates/certificates"
certificate_pdf_generator = "wkhtmltopdf"
certificate_auto_issue = "1"

[group]
group_enabled = "1"
group_allow_self_enrollment = "1"
group_max_members = "0"
group_show_members = "1"
group_chat_enabled = "1"

[exercise]
exercise_enabled = "1"
exercise_allow_resubmission = "1"
exercise_max_file_size = "256"
exercise_plagiarism_check = "0"

[forum]
forum_enabled = "1"
forum_max_attachment_size = "10"
forum_allow_anonymous = "0"
forum_email_notification = "1"

[chatroom]
chatroom_enabled = "1"
chatroom_max_participants = "50"
chatroom_log_retention_days = "90"

[blog]
blog_enabled = "1"
blog_allow_comments = "1"
blog_public_read = "0"

[wiki]
wiki_enabled = "1"
wiki_allow_version_history = "1"
wiki_max_pages_per_course = "100"

[glossary]
glossary_enabled = "1"
glossary_allow_user_terms = "1"
glossary_moderation_required = "1"

[webdav]
webdav_enabled = "1"
webdav_max_file_size = "256"
webdav_allowed_extensions = "pdf,doc,docx,xls,xlsx,ppt,pptx,zip,tar,gz,jpg,jpeg,png,gif,mp4,mp3,avi,webm,odt,ods"

[mail]
mail_enabled = "1"
mail_allow_attachments = "1"
mail_max_attachment_size = "10"
mail_bcc_self = "1"

[learning_context]
learning_context_enabled = "1"
learning_context_auto_create = "0"

[open_url]
open_url_enabled = "1"
open_url_max_url_length = "2048"

[repository]
repository_scorm_enabled = "1"
repository_h5p_enabled = "1"
repository_ims_enabled = "1"
repository_adaptive_enabled = "1"
repository_max_object_size = "512"

[calendar]
calendar_enabled = "1"
calendar_allow_user_events = "1"
calendar_share_with_course = "1"

[tasks]
tasks_enabled = "1"
tasks_allow_due_dates = "1"
tasks_priority_levels = "3"

[news]
news_enabled = "1"
news_allow_comments = "1"
news_max_items = "10"
news_email_digest = "0"
