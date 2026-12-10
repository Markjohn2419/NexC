#include <stdio.h>
#include <stdarg.h>
#include <string.h>

#define OUTPUT_SIZE      10000
#define MAX_INSTRUCTIONS 1000

/* Same layout as in y.y */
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

static char mipsOutput[OUTPUT_SIZE] = "";        /* .code section */
static char dataOutput[OUTPUT_SIZE] = "";        /* .data section */
static char assignmentOutput[OUTPUT_SIZE] = "";  /* current statement */

static unsigned int machineCode[MAX_INSTRUCTIONS];
static int instructionCount = 0;
static int nextRegister = 1;

int recordingAssignment = 0;   /* shared with y.y */

/* ---------- Machine code ---------- */

static unsigned int encodeI(int op, int rs, int rt, int imm) {
    return ((unsigned int)op << 26) |
           ((unsigned int)rs << 21) |
           ((unsigned int)rt << 16) |
           ((unsigned short)imm);
}

static unsigned int encodeR(int rs, int rt, int rd, int funct) {
    return ((unsigned int)rs << 21) |
           ((unsigned int)rt << 16) |
           ((unsigned int)rd << 11) |
           funct;
}

/* Byte offset of a variable in the data section */
static int findDataOffset(const char *variable) {
    char copy[OUTPUT_SIZE], name[100];
    int offset = 0;

    strcpy(copy, dataOutput);

    for (char *line = strtok(copy, "\n"); line; line = strtok(NULL, "\n")) {
        if (sscanf(line, "%99[^:]: .dword", name) == 1) {
            if (strcmp(name, variable) == 0)
                return offset;

            offset += 8;
        }
    }

    return 0;
}

/* Convert one MIPS instruction into 32-bit machine code (0 if unknown) */
static int encodeInstruction(const char *text, unsigned int *code) {
    char mnemonic[20], variable[100];
    int rd, rs, rt, imm;

    #define IS(name) (strcmp(mnemonic, name) == 0)

    if (sscanf(text, "%19s", mnemonic) != 1)
        return 0;

    if (IS("ld") || IS("sd")) {                       /* ld/sd rt,var(rs) */
        if (sscanf(text, "%*s r%d,%99[^ (](r%d)", &rt, variable, &rs) != 3)
            return 0;
        *code = encodeI(IS("ld") ? 0x37 : 0x3F, rs, rt, findDataOffset(variable));
    }
    else if (IS("daddiu")) {                          /* daddiu rt,rs,imm */
        if (sscanf(text, "%*s r%d,r%d,%d", &rt, &rs, &imm) != 3)
            return 0;
        *code = encodeI(0x19, rs, rt, imm);
    }
    else if (IS("daddu") || IS("dsubu")) {            /* op rd,rs,rt */
        if (sscanf(text, "%*s r%d,r%d,r%d", &rd, &rs, &rt) != 3)
            return 0;
        *code = encodeR(rs, rt, rd, IS("daddu") ? 0x2D : 0x2F);
    }
    else if (IS("dmult") || IS("ddiv")) {             /* op rs,rt */
        if (sscanf(text, "%*s r%d,r%d", &rs, &rt) != 2)
            return 0;
        *code = encodeR(rs, rt, 0, IS("dmult") ? 0x1C : 0x1E);
    }
    else if (IS("mflo")) {                            /* mflo rd */
        if (sscanf(text, "%*s r%d", &rd) != 1)
            return 0;
        *code = encodeR(0, 0, rd, 0x12);
    }
    else
        return 0;

    #undef IS
    return 1;
}

static void recordMachineCode(const char *text) {
    unsigned int code;

    if (instructionCount < MAX_INSTRUCTIONS && encodeInstruction(text, &code))
        machineCode[instructionCount++] = code;
}

/* ---------- Instruction output ---------- */

/* Add one instruction to the current statement (only while recording) */
static void addAssignmentInstruction(const char *text) {
    if (!recordingAssignment)
        return;

    strcat(assignmentOutput, text);
    strcat(assignmentOutput, "\n");
    recordMachineCode(text);
}

/* printf-style version of addAssignmentInstruction */
static void emit(const char *format, ...) {
    char line[100];
    va_list args;

    va_start(args, format);
    vsnprintf(line, sizeof line, format, args);
    va_end(args);

    addAssignmentInstruction(line);
}

/* Load a variable or a number into a register */
static void loadOperand(ExprValue value, int reg) {
    if (value.name[0] != '\0')
        emit("ld r%d,%s(r0)", reg, value.name);
    else
        emit("daddiu r%d,r0,%d", reg, value.intValue);
}

/* Register holding an operand: its temporary result, or a fresh load */
static int operandRegister(ExprValue value) {
    if (value.isTemporary)
        return value.resultRegister;

    int reg = nextRegister++;
    loadOperand(value, reg);
    return reg;
}

/* ---------- Used by y.y ---------- */

void addDataInt(char *name) {
    strcat(dataOutput, name);
    strcat(dataOutput, ": .dword\n");
}

void beginAssignmentCodegen(void) {
    assignmentOutput[0] = '\0';
    recordingAssignment = 1;
    nextRegister = 1;
}

/* Generate one operation and return the register holding its result */
int generateOperation(ExprValue a, ExprValue b, char op) {
    int leftReg = operandRegister(a);
    int rightReg = operandRegister(b);
    int resultReg = nextRegister++;

    switch (op) {
        case '+':
            emit("daddu r%d,r%d,r%d", resultReg, leftReg, rightReg);
            break;

        case '-':
            emit("dsubu r%d,r%d,r%d", resultReg, leftReg, rightReg);
            break;

        case '*':
        case '/':
            emit("%s r%d,r%d", op == '*' ? "dmult" : "ddiv", leftReg, rightReg);
            emit("mflo r%d", resultReg);
            break;
    }

    return resultReg;
}

/* Finish a statement: store the result in the variable */
void generateAssignment(char *name, ExprValue value) {
    char line[100];
    int resultReg = 1;

    if (value.isTemporary)
        resultReg = value.resultRegister;
    else
        loadOperand(value, 1);

    strcat(mipsOutput, assignmentOutput);

    sprintf(line, "sd r%d,%s(r0)", resultReg, name);
    strcat(mipsOutput, line);
    strcat(mipsOutput, "\n");
    recordMachineCode(line);

    recordingAssignment = 0;
}

void printMIPS(void) {
    printf("\nMIPS64 Assembly\n\n");
    printf(".data\n%s", dataOutput);
    printf("\n.code\n%s", mipsOutput);
}

void printBinaryHex(void) {
    printf("\nBinary / Hexadecimal\n\n");

    for (int i = 0; i < instructionCount; i++) {
        for (int bit = 31; bit >= 0; bit--)
            printf("%d", (machineCode[i] >> bit) & 1);

        printf("    %08X\n", machineCode[i]);
    }
}