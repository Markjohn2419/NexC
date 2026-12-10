%code requires {
    typedef struct {
        int type;
        int intValue;
        char charValue[256];
        char name[100];
        int initialized;
        int valid;
        int offset;

        char leftName[100];
        char rightName[100];
        int leftValue;
        int rightValue;
        char op;
        int resultRegister;
        int isTemporary;
    } ExprValue;
}

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "y.tab.h"

#define TYPE_INT 1
#define TYPE_CHAR 2
#define MAX_VARIABLES 100

/* Print a message and count it as an error */
#define REPORT(...) do { printf(__VA_ARGS__); errorCount++; } while (0)

typedef struct {
    char name[100];
    int type;
    int intValue;
    char charValue[256];
    int initialized;
    int offset;
} Variable;

/* Symbol table and error count */
Variable variables[MAX_VARIABLES];
int variableCount = 0;
int errorCount = 0;
int memoryOffset = 0;
char showOutput[10000] = "";

/* Lexer state (used by the scanner and yyerror) */
int tokenLine = 1;
int prevTokenLine = 1;
int lastToken = 0;
int prevToken = 0;
int lastLexErrorLine = 0;

/* From the scanner */
extern int yylex();
extern char *yytext;
extern FILE *yyin;

/* From the code generator */
extern int recordingAssignment;
int generateOperation(ExprValue a, ExprValue b, char op);
void generateAssignment(char *name, ExprValue value);
void beginAssignmentCodegen(void);
void addDataInt(char *name);
void printMIPS(void);
void printBinaryHex(void);

/* Defined in this file */
int findVariable(char *name);
void addVariable(char *name, int type, int value, char *text, int initialized);
void assignVariable(char *name, ExprValue value);
ExprValue makeInt(int value);
ExprValue makeChar(char *text);
ExprValue makeInvalid(void);
ExprValue getValue(char *name);
ExprValue calculate(ExprValue a, ExprValue b, char op);
void showValue(ExprValue value);
void yyerror(const char *s);
%}

%union {
    int num;
    char *str;
    ExprValue value;
}

%token START HOLD INT CHAR DO SHOW
%token LBRACE RBRACE ASSIGN DOT INVALID
%token <num> INTEGER
%token <str> IDENTIFIER STRING

%type <value> expression term factor operand

%%

program
    : START LBRACE variable_list statement_list print_list RBRACE
    ;

variable_list
    : variable_declaration variable_list
    | /* Empty */
    ;

variable_declaration
    : HOLD INT IDENTIFIER ASSIGN INTEGER DOT  { addVariable($3, TYPE_INT, $5, "", 1); }
    | HOLD INT IDENTIFIER DOT                 { addVariable($3, TYPE_INT, 0, "", 0); }
    | HOLD CHAR IDENTIFIER ASSIGN STRING DOT  { addVariable($3, TYPE_CHAR, 0, $5, 1); }
    | HOLD CHAR IDENTIFIER DOT                { addVariable($3, TYPE_CHAR, 0, "", 0); }
    | HOLD INT IDENTIFIER ASSIGN INTEGER error { yyerrok; }
    | HOLD error DOT                          { yyerrok; }
    ;

statement_list
    : statement statement_list
    | /* Empty */
    ;

statement
    : DO IDENTIFIER ASSIGN { beginAssignmentCodegen(); } operand DOT
                           { assignVariable($2, $5); }
    | DO error DOT         { recordingAssignment = 0; yyerrok; }
    ;

print_list
    : /* Empty */
    | SHOW operand DOT { showValue($2); } print_list
    ;

/* A value used by both DO and SHOW: an expression or a string */
operand
    : expression
    | STRING { $$ = makeChar($1); }
    ;

expression
    : expression '+' term { $$ = calculate($1, $3, '+'); }
    | expression '-' term { $$ = calculate($1, $3, '-'); }
    | term
    ;

term
    : term '*' factor { $$ = calculate($1, $3, '*'); }
    | term '/' factor { $$ = calculate($1, $3, '/'); }
    | factor
    ;

factor
    : INTEGER            { $$ = makeInt($1); }
    | IDENTIFIER         { $$ = getValue($1); }
    | '(' expression ')' { $$ = $2; }
    ;

%%

/* ---------- Helpers ---------- */

/* Copy a quoted string into dest without the surrounding quotes */
static void stripQuotes(char *dest, const char *text) {
    strncpy(dest, text + 1, 255);
    dest[255] = '\0';

    char *quote = strrchr(dest, '"');
    if (quote) *quote = '\0';
}

static void reportUndeclared(const char *name) {
    REPORT("Line %d: Semantic Error - Undeclared variable '%s'\n", tokenLine, name);
}

/* ---------- Symbol table ---------- */

int findVariable(char *name) {
    for (int i = 0; i < variableCount; i++)
        if (strcmp(variables[i].name, name) == 0)
            return i;

    return -1;
}

void addVariable(char *name, int type, int value, char *text, int initialized) {
    if (findVariable(name) != -1) {
        REPORT("Semantic Error: Duplicate variable '%s'\n", name);
        return;
    }

    if (variableCount >= MAX_VARIABLES) {
        REPORT("Semantic Error: Variable limit reached\n");
        return;
    }

    Variable *v = &variables[variableCount];

    strcpy(v->name, name);
    v->type = type;
    v->intValue = value;
    v->initialized = initialized;
    v->offset = memoryOffset;
    v->charValue[0] = '\0';

    if (type == TYPE_INT)
        memoryOffset += 8;

    if (type == TYPE_CHAR && initialized)
        stripQuotes(v->charValue, text);

    if (type == TYPE_INT && initialized)
        addDataInt(name);

    variableCount++;
}

/* DO name = value. : check the types, then store the value */
void assignVariable(char *name, ExprValue value) {
    int i = findVariable(name);

    if (i == -1) {
        reportUndeclared(name);
    }
    else if (value.valid && variables[i].type != value.type) {
        REPORT("Line %d: Semantic Error - Type mismatch for '%s'\n", tokenLine, name);
    }
    else if (value.valid) {
        variables[i].initialized = value.initialized;

        if (value.type == TYPE_INT) {
            variables[i].intValue = value.intValue;
            generateAssignment(name, value);
        }
        else {
            strcpy(variables[i].charValue, value.charValue);
        }
    }

    recordingAssignment = 0;
}

/* ---------- Values ---------- */

ExprValue makeInvalid(void) {
    ExprValue result = {0};
    return result;
}

ExprValue makeInt(int value) {
    ExprValue result = {0};

    result.type = TYPE_INT;
    result.intValue = value;
    result.initialized = 1;
    result.valid = 1;

    return result;
}

ExprValue makeChar(char *text) {
    ExprValue result = {0};

    result.type = TYPE_CHAR;
    result.initialized = 1;
    result.valid = 1;
    stripQuotes(result.charValue, text);

    return result;
}

ExprValue getValue(char *name) {
    int i = findVariable(name);

    if (i == -1) {
        reportUndeclared(name);
        return makeInvalid();
    }

    ExprValue result = {0};

    result.type = variables[i].type;
    result.intValue = variables[i].intValue;
    result.offset = variables[i].offset;
    result.initialized = variables[i].initialized;
    result.valid = 1;
    strcpy(result.name, name);
    strcpy(result.charValue, variables[i].charValue);

    return result;
}

ExprValue calculate(ExprValue a, ExprValue b, char op) {
    if (!a.valid || !b.valid)
        return makeInvalid();

    if (a.type != TYPE_INT || b.type != TYPE_INT) {
        REPORT("Semantic Error: Arithmetic requires INT values\n");
        return makeInvalid();
    }

    ExprValue result = makeInt(0);

    if (!a.initialized || !b.initialized) {
        result.initialized = 0;
        return result;
    }

    if (op == '/' && b.intValue == 0) {
        REPORT("Semantic Error: Division by zero\n");
        return makeInvalid();
    }

    switch (op) {
        case '+': result.intValue = a.intValue + b.intValue; break;
        case '-': result.intValue = a.intValue - b.intValue; break;
        case '*': result.intValue = a.intValue * b.intValue; break;
        case '/': result.intValue = a.intValue / b.intValue; break;
    }

    result.op = op;

    if (recordingAssignment) {
        result.resultRegister = generateOperation(a, b, op);
        result.isTemporary = 1;
    }

    return result;
}

void showValue(ExprValue value) {
    char output[300];

    if (!value.valid || !value.initialized)
        return;

    if (value.type == TYPE_INT)
        sprintf(output, "%d\n", value.intValue);
    else
        sprintf(output, "%s\n", value.charValue);

    strcat(showOutput, output);
}

/* ---------- Errors and main ---------- */

void yyerror(const char *s) {
    if (lastToken == INVALID && lastLexErrorLine == tokenLine)
        return;

    errorCount++;

    if (tokenLine > prevTokenLine)
        printf("Line %d: Syntax Error - Missing period '.'\n", prevTokenLine);
    else
        printf("Line %d: Syntax Error near '%s'\n", tokenLine, yytext);
}

int main(int argc, char *argv[]) {
    printf("Welcome to NexC!\n\n");

    if (argc > 1) {
        yyin = fopen(argv[1], "r");

        if (!yyin) {
            printf("Error: Cannot open file.\n");
            return 1;
        }
    }

    yyparse();

    if (errorCount == 0) {
        printf("%s", showOutput);

        printMIPS();
        printBinaryHex();

        printf("\nCompilation finished: no errors.\n");
    }
    else {
        printf("\nCompilation failed with %d error(s).\n", errorCount);
    }

    return 0;
}