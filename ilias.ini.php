; ===========================================================================
; ILIAS Global Configuration - ABS University (Coolify/Docker)
; Auto-generated at runtime by docker-entrypoint.sh
; Use as reference/template only
; ===========================================================================

[server]
http_path = "${ILIAS_PROTOCOL:-https}://${ILIAS_DOMAIN:-ecampus.abs-univ.com}"
absolute_path = "/var/www/ilias"
presetting = ""

[clients]
path = "public/data"
inifile = "client.ini.php"
datadir = "${ILIAS_DATA_DIR:-/var/www/ilias-data}"
default = "abs"
list = "abs"

[setup]
pass = "${ILIAS_SETUP_PASS:-AbsUni2025Setup!}"

[tools]
convert = "/usr/bin/convert"
zip = "/usr/bin/zip"
unzip = "/usr/bin/unzip"
java = "/usr/bin/java"
ffmpeg = "/usr/bin/ffmpeg"
wkhtmltopdf = "/usr/bin/wkhtmltopdf"
nodejs = "/usr/bin/node"

[log]
path = "${ILIAS_LOG_DIR:-/var/www/ilias-data/logs}"
file = "ilias.log"
enabled = "${ILIAS_ENABLE_LOG:-1}"
level = "${ILIAS_LOG_LEVEL:-WARNING}"
error_path = "${ILIAS_LOG_DIR:-/var/www/ilias-data/logs}/errors"

[security]
session_cookie_httponly = "1"
session_cookie_secure = "1"
session_use_strict_mode = "1"
csrf_enabled = "1"
password_min_length = "8"
password_require_uppercase = "1"
password_require_lowercase = "1"
password_require_number = "1"
password_require_special = "0"
account_lockout_enabled = "1"
account_lockout_max_attempts = "5"
account_lockout_duration = "900"
registration_captcha = "1"

[mail]
mail_protocol = "smtp"
mail_host = "${ILIAS_SMTP_HOST:-mailhog}"
mail_port = "${ILIAS_SMTP_PORT:-1025}"
mail_username = "${ILIAS_SMTP_USERNAME:-}"
mail_password = "${ILIAS_SMTP_PASSWORD:-}"
mail_encryption = "${ILIAS_SMTP_ENCRYPTION:-none}"
mail_from_address = "${ILIAS_MAIL_FROM_ADDRESS:-noreply@ecampus.abs-univ.com}"
mail_from_name = "${ILIAS_MAIL_FROM_NAME:-eCampus ABS University}"
mail_use_auth = "0"
mail_bounce_address = "${ILIAS_BOUNCE_ADDRESS:-bounce@ecampus.abs-univ.com}"

[language]
default_language = "fr"
default_user_language = "fr"
available_languages = "fr,en,ar"
language_switch = "1"
fallback_language = "en"

[authentication]
auth_method = "passwd"
session_timeout = "3600"
remember_me_days = "7"
password_hash = "argon2id"

[search]
search_engine = "lucene"
search_full_text = "1"
search_index_path = "/var/www/ilias-data/index"

[upload]
upload_max_size = "256"
upload_allowed_extensions = "pdf,doc,docx,xls,xlsx,ppt,pptx,zip,tar,gz,jpg,jpeg,png,gif,mp4,mp3,avi,webm,scss,less,css,js,html,svg,odt,ods"
upload_chunked = "1"
upload_chunk_size = "10"

[repository]
repository_default_view = "session"
repository_scorm_enabled = "1"
repository_h5p_enabled = "1"
repository_ims_enabled = "1"
repository_adaptive_enabled = "1"

[certificate]
certificate_pdf_generator = "wkhtmltopdf"

[export_import]
export_enabled = "1"
import_enabled = "1"
export_formats = "xml,zip,scorm,ims"
import_max_size = "256"

[admin]
admin_email = "admin@ecampus.abs-univ.com"
admin_notification_email = "admin@ecampus.abs-univ.com"

[data_protection]
gdpr_enabled = "1"
gdpr_data_retention_days = "730"
ip_anonymization = "1"
cookie_consent = "1"
cookie_consent_text = "Ce site utilise des cookies pour améliorer votre expérience d'apprentissage."

[caching]
cache_enabled = "1"
cache_type = "files"
cache_lifetime = "3600"

[authentication_ldap]
sso_enabled = "0"
sso_server = "ldap.abs-univ.com"
sso_port = "389"
sso_base_dn = "dc=abs-univ,dc=com"
sso_user_dn_template = "uid=%s,ou=users,dc=abs-univ,dc=com"
sso_search_filter = "(&(objectClass=inetOrgPerson)(uid=%s))"
sso_sync_on_login = "1"
sso_attribute_map_login = "uid"
sso_attribute_map_firstname = "givenName"
sso_attribute_map_lastname = "sn"
sso_attribute_map_email = "mail"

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
