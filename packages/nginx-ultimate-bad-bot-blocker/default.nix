{pkgs, ...}:
pkgs.fetchFromGitHub {
  owner = "mitchellkrogza";
  repo = "nginx-ultimate-bad-bot-blocker";
  rev = "master";
  hash = "sha256-nzSiDoTfXrUxxB7wU+bTs06hTi9QY/JlcKI2nukLlCQ=";
}
