{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage {
  pname = "sqlite-icu";
  version = "1.0.0";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "karlb";
    repo = "sqlite-icu";
    rev = "859d7005078c9903328623e62ab71067594de1c6";
    hash = "sha256-m3Z8S/mfiGemm6vZUyC8PCqdwmLO0Bvaqc4z0uZ3y4w=";
  };

  nativeBuildInputs = with pkgs; [ pkg-config ];

  buildInputs = with pkgs; [
    icu
    sqlite
    setuptools
  ];
}
