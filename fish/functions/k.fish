# Usage: k <project> <environment>   switch kubectl context
#        k <anything else>           kubectl
#
# `k shop prod` switches to the context named shop-prod, or ending in
# -shop-prod (cloud providers add a prefix). The names come from kubectl, so
# none are listed here. The switch applies to every open terminal.
function k --wraps kubectl --description 'kubectl, plus: k <project> <environment> switches context'
    if test (count $argv) -eq 2; and not string match -q -- '-*' $argv
        set -l name "$argv[1]-$argv[2]"
        set -l found
        for context in (command kubectl config get-contexts -o name 2>/dev/null)
            if test "$context" = "$name"
                set found $context
                break
            else if string match -q -- "*-$name" $context
                set -a found $context
            end
        end
        if test (count $found) -gt 1
            echo "k: more than one context matches $name: $found" >&2
            return 1
        else if set -q found[1]
            command kubectl config use-context $found
            return
        end
    end
    command kubectl $argv
end
