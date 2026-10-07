# Partes comuns das receitas do Orbe (incluído por cada PKGBUILD).
# A fonte é o próprio repositório (~/Orbe); a versão vem do git.
_repo="$(cd "$startdir/../.." && pwd)"
_home="$_repo/home"
pkgver() { printf '0.r%s.%s' "$(git -C "$_repo" rev-list --count HEAD)" "$(git -C "$_repo" rev-parse --short HEAD)"; }
url="https://github.com/proftiago/orbe"
license=('MIT')
arch=('any')
