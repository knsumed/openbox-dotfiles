# Pill prompt for bash and zsh. It uses the terminal's colours, so it follows the theme.
if [ -n "$ZSH_VERSION" ]; then
  PROMPT=$'%{\e[34m%}\ue0b6%{\e[30;44m%}%~%{\e[0;34m%}\ue0b4%{\e[32m%} ❯%{\e[0m%} '
elif [ -n "$BASH_VERSION" ]; then
  PS1=$'\\[\e[34m\\]\ue0b6\\[\e[30;44m\\]\\w\\[\e[0;34m\\]\ue0b4\\[\e[32m\\] ❯\\[\e[0m\\] '
fi
alias fetch='dots fetch'
