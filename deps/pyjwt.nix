{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "pyjwt";
  version = "2.9.0";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "jpadilla";
    repo = "pyjwt";
    tag = version;
    hash = "sha256-z1sqaSeign0ZDFcg94cli0fIVBxcK14VUlgP+mSaxRA=";
  };

  propagatedBuildInputs = with python.pkgs; [
    sphinxHook
    sphinx-rtd-theme
    zope-interface
  ];

  nativeBuildInputs = [ setuptools ];
}
