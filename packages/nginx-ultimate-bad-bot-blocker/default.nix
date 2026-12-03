{pkgs, ...}:
pkgs.fetchFromGitHub {
  owner = "mitchellkrogza";
  repo = "nginx-ultimate-bad-bot-blocker";
  rev = "master";
  hash = "sha256-DFpMNPWD4NSNFftvIlBC9L4JiVqvjuDRJgZh4tpCdEY=";
}
