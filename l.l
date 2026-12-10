%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "y.tab.h"

/* Shared with y.y */
extern int errorCount;
extern int tokenLine, prevTokenLine;
extern int lastToken, prevToken;
extern int lastLexErrorLine;

/* Record the token's position, then return it to the parser */
#define TOKEN(t) do { \
    prevTokenLine = tokenLine; \
    prevToken = lastToken; \
    tokenLine = yylineno; \
    lastToken = (t); \
    return (t); \
} while (0)

/* Same as TOKEN, but also saves the text (identifiers and strings) */
#define TOKEN_TEXT(t) do { yylval.str = strdup(yytext); TOKEN(t); } while (0)

/* Report a lexical error and return INVALID to the parser */
#define LEX_ERROR(kind, what) do { \
    tokenLine = lastLexErrorLine = yylineno; \
    lastToken = INVALID; \
    printf("Line %d: " kind " Error - Invalid " what " '%s'\n", yylineno, yytext); \
    errorCount++; \
    return INVALID; \
} while (0)
%}

%option yylineno noyywrap

ALNUM    [a-zA-Z0-9]
SPECIAL  [@_]
IDENT    ([a-zA-Z]|{SPECIAL}{ALNUM})({ALNUM}|{SPECIAL}{ALNUM})*

%%

[ \t\r\n]+              ;

"START"                 { TOKEN(START); }
"HOLD"                  { TOKEN(HOLD); }
"INT"                   { TOKEN(INT); }
"CHAR"                  { TOKEN(CHAR); }
"DO"                    { TOKEN(DO); }
"SHOW"                  { TOKEN(SHOW); }

\"[^\"]*\"              { TOKEN_TEXT(STRING); }

"{"                     { TOKEN(LBRACE); }
"}"                     { TOKEN(RBRACE); }
"="                     { TOKEN(ASSIGN); }
"."                     { TOKEN(DOT); }

[0-9]+                  { yylval.num = atoi(yytext); TOKEN(INTEGER); }

[-+*/()]                { TOKEN(yytext[0]); }

{IDENT}                 { TOKEN_TEXT(IDENTIFIER); }

({ALNUM}|{SPECIAL})+    { LEX_ERROR("Identifier", "identifier"); }

.                       { LEX_ERROR("Lexical", "character"); }

%%