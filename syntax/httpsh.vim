if exists("b:current_syntax")
  finish
endif

runtime! syntax/sh.vim
unlet! b:current_syntax

syntax region httpshBlock matchgroup=httpshDelimiter start=/^@curl\>.*$/ end=/^@end$/ contains=httpshMethod,httpshHeader,httpshBodyJson keepend
syntax match httpshCurlFlags /\s\+.*/ contained containedin=httpshDelimiter
syntax match httpshMethod /^\s*\(GET\|POST\|PUT\|PATCH\|DELETE\|HEAD\|OPTIONS\)\>/ contained containedin=httpshBlock nextgroup=httpshURL
syntax match httpshURL /\s\+\S\+/ contained
syntax match httpshHeader /^\s*[A-Za-z-]\+:\s\+.*$/ contained containedin=httpshBlock contains=httpshHeaderKey,httpshHeaderValue
syntax match httpshHeaderKey /^[A-Za-z-]\+/ contained
syntax match httpshHeaderValue /:\s\+.*/ contained

syntax match httpshSeparator /^---$/

highlight default link httpshSeparator Comment
highlight default link httpshDelimiter Keyword
highlight default link httpshCurlFlags Special
highlight default link httpshMethod Type
highlight default link httpshURL Underlined
highlight default link httpshHeaderKey Identifier
highlight default link httpshHeaderValue String

let b:current_syntax = "httpsh"
