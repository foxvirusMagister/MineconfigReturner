set nocompatible
filetype off

set rtp+=~/.vim/bundle/Vundle.vim
call vundle#begin()

Plugin 'VundleVim/Vundle.vim'

Plugin 'dense-analysis/ale'

Plugin 'sheerun/vim-polyglot'

call vundle#end()
filetype plugin indent on



"Все что не плагины ниже этой строки


let g:ale_completion_enabled = 1
set number

let g:ale_linters = {'python': ['pylint', 'flake8', 'ruff', 'pylsp'], 'text':[], 'spec':[]}

let g:ale_lsp_suggestions = 1

let g:ale_lsp_auto_hover = 1
