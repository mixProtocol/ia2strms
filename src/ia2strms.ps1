param(
    [Parameter(Mandatory=$true)]
    [string]$XmlUrl
)

# --- Configuration Variables ---
# 1. The destination directory for the new .strm files.
#    This creates a folder named 'StreamFiles' in the current script directory.
$OutputDirectory = Join-Path -Path (Split-Path -Parent $MyInvocation.MyCommand.Definition) -ChildPath "StreamFiles"

# 2. The XPath query to select the desired objects.
#    You MUST adjust this to match your XML structure.
#    Example: If your XML is <Root><Movie name="..."/></Root>, use "//Movie"
$XPath = "//Item"

# 3. The XML attribute containing the name (used for the filename and content).
$NameAttribute = "name"

# --- Script Logic ---

Write-Host "--- XML File Splitter ---"
Write-Host "URL to process: $XmlUrl"

# 1. Create the output directory if it doesn't exist
if (-not (Test-Path -Path $OutputDirectory)) {
    Write-Host "Creating output directory: $OutputDirectory"
    New-Item -Path $OutputDirectory -ItemType Directory | Out-Null
}

# 2. Download the XML content
Write-Host "Downloading and parsing XML content..."
try {
    # Use Invoke-RestMethod for direct object conversion of the XML
    $XmlData = Invoke-RestMethod -Uri $XmlUrl
}
catch {
    Write-Host "ERROR: Could not retrieve XML from $XmlUrl. $($_.Exception.Message)" -ForegroundColor Red
    return
}

# 3. Select the target nodes/objects using XPath
try {
    # Select-Xml is the robust way to handle XML parsing and XPath queries
    $Nodes = Select-Xml -Xml $XmlData -XPath $XPath
}
catch {
    Write-Host "ERROR: Failed to parse XML structure. Check the XPath query: '$XPath'" -ForegroundColor Red
    return
}

# 4. Loop through each selected node, extract the name, and write the file
$FileCount = 0
Write-Host "Found $($Nodes.Count) objects. Creating files..."

foreach ($Node in $Nodes) {
    # Get the value of the specified attribute (e.g., 'name')
    $FileNameBase = $Node.Node.Attributes.$NameAttribute.Value

    if (-not [string]::IsNullOrWhiteSpace($FileNameBase)) {
        # Sanitize the name to ensure it's a valid filename
        $SafeFileNameBase = $FileNameBase -replace '[\\/:*?"<>|]', '_'
        
        # Construct the final filename with the .strm suffix
        $FileName = "$($SafeFileNameBase).strm"
        
        # Construct the full path
        $OutputPath = Join-Path -Path $OutputDirectory -ChildPath $FileName
        
        # The content of the file should be the name attribute's value itself.
        $Content = $FileNameBase
        
        # Write the content to the new file
        $Content | Set-Content -Path $OutputPath -Force
        $FileCount++
    }
}

Write-Host "---"
Write-Host "Processing Complete." -ForegroundColor Green
Write-Host "Successfully created $FileCount .strm files in $OutputDirectory" -ForegroundColor Green