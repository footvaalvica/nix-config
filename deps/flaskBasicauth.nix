{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "flask-basicauth";
  version = "0.2.0";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "jpvanhal";
    repo = "flask-basicauth";
    rev = "v${version}";
    sha256 = "sha256-han0OjMI1XmuWKHGVpk+xZB+/+cpV1I+659zOG3hcPY=";
  };

  propagatedBuildInputs = with python.pkgs; [
    flask
  ];

  nativeBuildInputs = [ setuptools ];
}
